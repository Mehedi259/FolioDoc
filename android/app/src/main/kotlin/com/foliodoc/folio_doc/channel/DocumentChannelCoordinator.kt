package com.foliodoc.folio_doc.channel

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.foliodoc.folio_doc.discovery.DocumentScanner
import com.foliodoc.folio_doc.discovery.ResolvedDocumentFile
import com.foliodoc.folio_doc.discovery.UriFileResolver
import com.foliodoc.folio_doc.permission.StorageAccessManager
import com.foliodoc.folio_doc.sharing.DirectShareManager
import com.foliodoc.folio_doc.sharing.ShareDispatchResult
import com.foliodoc.folio_doc.sharing.ShareTarget
import com.foliodoc.folio_doc.word.LegacyDocExtractor
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Coordinates native Android platform channels for document scanning, direct sharing,
 * external open-with intent ingestion, storage permissions, and legacy .doc extraction.
 */
class DocumentChannelCoordinator(
    private val activity: Activity,
    private val documentScanner: DocumentScanner = DocumentScanner(),
    private val uriFileResolver: UriFileResolver = UriFileResolver(),
    private val directShareManager: DirectShareManager = DirectShareManager(uriFileResolver),
    private val storageAccessManager: StorageAccessManager = StorageAccessManager(),
    private val legacyDocExtractor: LegacyDocExtractor = LegacyDocExtractor(),
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private var methodChannel: MethodChannel? = null
    private var incomingEventSink: EventChannel.EventSink? = null
    private var pendingIncomingDocument: Map<String, Any>? = null

    fun attach(flutterEngine: FlutterEngine, initialIntent: Intent?) {
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).apply {
            setMethodCallHandler(::handleMethodCall)
        }

        EventChannel(messenger, INCOMING_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    incomingEventSink = events
                    val pending = pendingIncomingDocument
                    if (pending != null && events != null) {
                        events.success(pending)
                        pendingIncomingDocument = null
                    }
                }

                override fun onCancel(arguments: Any?) {
                    incomingEventSink = null
                }
            },
        )

        initialIntent?.let { handleIncomingIntent(it, emitToStream = false) }
    }

    fun handleIncomingIntent(intent: Intent, emitToStream: Boolean = true) {
        val uri = extractUriFromIntent(intent) ?: return
        scope.launch {
            val resolved = uriFileResolver.resolveToLocalFile(activity, uri) ?: return@launch
            val payload = resolved.toChannelMap()
            val sink = incomingEventSink
            if (emitToStream && sink != null) {
                sink.success(payload)
            } else {
                pendingIncomingDocument = payload
            }
        }
    }

    fun dispose() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        incomingEventSink = null
        scope.cancel()
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scanDeviceDocuments" -> {
                scope.launch {
                    try {
                        val docs = documentScanner.scanDocuments(activity)
                        result.success(docs)
                    } catch (e: Exception) {
                        result.error("SCAN_ERROR", e.localizedMessage, null)
                    }
                }
            }

            "getStoragePermissionState" -> {
                result.success(storageAccessManager.getPermissionState(activity))
            }

            "requestStoragePermission" -> {
                val alreadyGranted = storageAccessManager.requestStorageAccess(activity)
                result.success(alreadyGranted)
            }

            "getAvailableShareTargets" -> {
                result.success(directShareManager.getAvailableTargets(activity))
            }

            "shareDocument" -> {
                val filePath = call.argument<String>("filePath")
                val targetId = call.argument<String>("target")
                val fallbackToChooser = call.argument<Boolean>("fallbackToChooser") ?: false
                if (filePath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing filePath", null)
                    return
                }
                scope.launch {
                    when (
                        val dispatch = directShareManager.shareDocument(
                            activity = activity,
                            rawPathOrUri = filePath,
                            target = ShareTarget.fromId(targetId),
                            fallbackToChooserIfMissing = fallbackToChooser,
                        )
                    ) {
                        is ShareDispatchResult.Launched -> result.success(
                            mapOf(
                                "status" to "launched",
                                "target" to dispatch.targetId,
                                "packageName" to dispatch.packageName,
                            ),
                        )

                        is ShareDispatchResult.NotInstalled -> result.success(
                            mapOf(
                                "status" to "not_installed",
                                "target" to dispatch.targetId,
                                "displayName" to dispatch.displayName,
                            ),
                        )

                        is ShareDispatchResult.Failed -> result.error(
                            "SHARE_FAILED",
                            dispatch.message,
                            null,
                        )
                    }
                }
            }

            "getInitialIncomingDocument" -> {
                val pending = pendingIncomingDocument
                pendingIncomingDocument = null
                result.success(pending)
            }

            "resolveUri" -> {
                val rawUri = call.argument<String>("uri")
                if (rawUri.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing uri", null)
                    return
                }
                scope.launch {
                    val resolved = uriFileResolver.resolveToLocalFile(activity, Uri.parse(rawUri))
                    result.success(resolved?.toChannelMap())
                }
            }

            "extractLegacyDoc" -> {
                val filePath = call.argument<String>("filePath")
                val forceFallback = call.argument<Boolean>("forceFallback") ?: false
                if (filePath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing filePath", null)
                    return
                }
                scope.launch {
                    try {
                        val extracted = legacyDocExtractor.extract(
                            path = filePath,
                            forceDocxTextFallback = forceFallback,
                        )
                        result.success(
                            mapOf(
                                "format" to extracted.format,
                                "paragraphs" to extracted.paragraphs,
                                "isEncrypted" to extracted.isEncrypted,
                            ),
                        )
                    } catch (e: Exception) {
                        result.error("DOC_PARSE_ERROR", e.localizedMessage, null)
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun extractUriFromIntent(intent: Intent): Uri? {
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            }

            else -> null
        }
    }

    private fun ResolvedDocumentFile.toChannelMap(): Map<String, Any> = mapOf(
        "id" to path,
        "name" to name,
        "path" to path,
        "extension" to extension,
        "sizeBytes" to sizeBytes,
        "lastModifiedMs" to lastModifiedMs,
        "folderName" to "Opened Externally",
        "source" to "external",
    )

    companion object {
        const val METHOD_CHANNEL = "com.foliodoc.folio_doc/documents"
        const val INCOMING_EVENT_CHANNEL = "com.foliodoc.folio_doc/incoming_documents"
    }
}


package com.foliodoc.folio_doc.word

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.File
import java.io.StringReader
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.charset.Charset
import java.util.zip.ZipInputStream
import kotlin.math.min

/**
 * Pure-Kotlin offline extractor for legacy Word (.doc OLE2 Word 97-2003 and RTF) documents,
 * plus an OOXML fallback extractor for exotic .docx files when rich widget parsing fails.
 */
class LegacyDocExtractor {

    data class ExtractedDocContent(
        val format: String,
        val paragraphs: List<String>,
        val isEncrypted: Boolean = false,
    )

    suspend fun extract(
        path: String,
        forceDocxTextFallback: Boolean = false,
    ): ExtractedDocContent = withContext(Dispatchers.IO) {
        val file = File(path)
        if (!file.exists() || !file.canRead()) {
            throw IllegalStateException("File cannot be read.")
        }

        val bytes = file.readBytes()
        if (bytes.size < 8) {
            return@withContext ExtractedDocContent("doc", emptyList())
        }

        // Handle ZIP (.docx) files cleanly: redirect to rich viewer unless fallback requested.
        if (bytes[0] == 0x50.toByte() && bytes[1] == 0x4B.toByte() &&
            bytes[2] == 0x03.toByte() && bytes[3] == 0x04.toByte()
        ) {
            if (forceDocxTextFallback) {
                return@withContext ExtractedDocContent("docx_text", extractDocxXmlFallback(file))
            }
            return@withContext ExtractedDocContent("docx", emptyList())
        }

        // Handle RTF files saved with .doc extension.
        if (bytes.size >= 5 && String(bytes, 0, 5, Charsets.US_ASCII) == "{\\rtf") {
            val rtfParagraphs = parseRtf(String(bytes, Charsets.ISO_8859_1))
            return@withContext ExtractedDocContent("rtf", rtfParagraphs)
        }

        // Check OLE2 Compound File signature: D0 CF 11 E0 A1 B1 1A E1
        val isOle2 = bytes.size >= 512 &&
            bytes[0] == 0xD0.toByte() && bytes[1] == 0xCF.toByte() &&
            bytes[2] == 0x11.toByte() && bytes[3] == 0xE0.toByte() &&
            bytes[4] == 0xA1.toByte() && bytes[5] == 0xB1.toByte() &&
            bytes[6] == 0x1A.toByte() && bytes[7] == 0xE1.toByte()

        if (!isOle2) {
            // Plain text or HTML fallback saved with .doc extension.
            val text = String(bytes, Charsets.UTF_8)
            val lines = normalizeTextToParagraphs(stripHtmlIfNeeded(text))
            return@withContext ExtractedDocContent("text", lines)
        }

        extractOle2WordDocument(bytes)
    }

    private fun extractOle2WordDocument(bytes: ByteArray): ExtractedDocContent {
        val ole = Ole2Reader(bytes)
        val wordDocBytes = ole.readStream("WordDocument")
            ?: return ExtractedDocContent("doc", emptyList())

        if (wordDocBytes.size < 0x01B0) {
            return ExtractedDocContent("doc", emptyList())
        }

        val fib = ByteBuffer.wrap(wordDocBytes).order(ByteOrder.LITTLE_ENDIAN)
        val flags = fib.getShort(10).toInt() and 0xFFFF
        val isEncrypted = (flags and 0x0100) != 0
        if (isEncrypted) {
            return ExtractedDocContent("doc", emptyList(), isEncrypted = true)
        }

        val use1Table = (flags and 0x0200) != 0
        val tableStreamName = if (use1Table) "1Table" else "0Table"
        val tableBytes = ole.readStream(tableStreamName)

        // Attempt structured Word 97-2003 Piece Table extraction via fcClx / lcbClx (offset 0x01A2).
        if (tableBytes != null && wordDocBytes.size >= 0x01AA) {
            val fcClx = fib.getInt(0x01A2)
            val lcbClx = fib.getInt(0x01A6)
            if (fcClx >= 0 && lcbClx > 4 && fcClx + lcbClx <= tableBytes.size) {
                val rawText = extractViaPieceTable(wordDocBytes, tableBytes, fcClx, lcbClx)
                if (rawText.isNotBlank()) {
                    return ExtractedDocContent("doc", normalizeTextToParagraphs(rawText))
                }
            }
        }

        // Fallback: extract text via FibRgLw ccpText (offset 0x004C) starting at fcMin (offset 0x0018).
        val fcMin = fib.getInt(0x0018).coerceIn(0, wordDocBytes.size)
        val fcMac = fib.getInt(0x001C).coerceIn(fcMin, wordDocBytes.size)
        val fallbackRaw = if (fcMac > fcMin) {
            extractPrintableRuns(wordDocBytes, fcMin, fcMac)
        } else {
            extractPrintableRuns(wordDocBytes, 0x0200.coerceAtMost(wordDocBytes.size), wordDocBytes.size)
        }
        return ExtractedDocContent("doc", normalizeTextToParagraphs(fallbackRaw))
    }

    private fun extractViaPieceTable(
        wordDoc: ByteArray,
        tableStream: ByteArray,
        fcClx: Int,
        lcbClx: Int,
    ): String {
        var pos = fcClx
        val end = fcClx + lcbClx
        while (pos < end) {
            val clxt = tableStream[pos].toInt() and 0xFF
            if (clxt == 0x01) {
                // Grpprl entry: 1 byte type + 2 byte size + payload
                if (pos + 3 > end) break
                val cb = ((tableStream[pos + 1].toInt() and 0xFF) or
                    ((tableStream[pos + 2].toInt() and 0xFF) shl 8))
                pos += 3 + cb
            } else if (clxt == 0x02) {
                // Pcdt: 1 byte clxt + 4 byte lcb + PlcPcd
                if (pos + 5 > end) break
                val tblBuf = ByteBuffer.wrap(tableStream).order(ByteOrder.LITTLE_ENDIAN)
                val lcb = tblBuf.getInt(pos + 1)
                val plcStart = pos + 5
                val plcEnd = min(plcStart + lcb, end)
                if (lcb < 16 || plcStart + 16 > plcEnd) break

                // PlcPcd has (n + 1) 4-byte CPs followed by n 8-byte PCDs => lcb = 4*(n+1) + 8*n = 12*n + 4
                val pieceCount = (lcb - 4) / 12
                if (pieceCount <= 0) break

                val out = StringBuilder()
                val cp1252 = Charset.forName("windows-1252")
                val pcdBase = plcStart + (pieceCount + 1) * 4

                for (i in 0 until pieceCount) {
                    val cpStart = tblBuf.getInt(plcStart + i * 4)
                    val cpEnd = tblBuf.getInt(plcStart + (i + 1) * 4)
                    val charCount = cpEnd - cpStart
                    if (charCount <= 0) continue

                    val pcdOffset = pcdBase + i * 8
                    if (pcdOffset + 8 > plcEnd) break
                    val fcRaw = tblBuf.getInt(pcdOffset + 2)
                    val isCompressed = (fcRaw and 0x40000000) != 0

                    if (isCompressed) {
                        val byteOffset = (fcRaw and 0x3FFFFFFF) ushr 1
                        val available = (wordDoc.size - byteOffset).coerceAtLeast(0)
                        val len = min(charCount, available)
                        if (len > 0) {
                            out.append(String(wordDoc, byteOffset, len, cp1252))
                        }
                    } else {
                        val byteOffset = fcRaw and 0x3FFFFFFF
                        val byteLen = charCount * 2
                        val available = (wordDoc.size - byteOffset).coerceAtLeast(0)
                        val len = min(byteLen, available) and 0xFFFFFFFE.toInt()
                        if (len > 0) {
                            out.append(String(wordDoc, byteOffset, len, Charsets.UTF_16LE))
                        }
                    }
                }
                return out.toString()
            } else {
                break
            }
        }
        return ""
    }

    private fun extractPrintableRuns(bytes: ByteArray, start: Int, end: Int): String {
        val sb = StringBuilder()
        var i = start
        while (i < end) {
            val b = bytes[i].toInt() and 0xFF
            if (b == 0x0D || b == 0x0A) {
                sb.append('\n')
            } else if (b == 0x09) {
                sb.append('\t')
            } else if (b in 0x20..0x7E) {
                sb.append(b.toChar())
            }
            i++
        }
        return sb.toString()
    }

    private fun normalizeTextToParagraphs(raw: String): List<String> {
        val cleaned = StringBuilder()
        var inFieldCode = false
        var i = 0
        while (i < raw.length) {
            when (val ch = raw[i]) {
                '\u0013' -> inFieldCode = true
                '\u0014' -> inFieldCode = false
                '\u0015' -> inFieldCode = false
                else -> if (!inFieldCode) {
                    when (ch) {
                        '\r' -> cleaned.append('\n')
                        '\u000B' -> cleaned.append('\n')
                        '\u000C' -> cleaned.append("\n\n")
                        '\u0007' -> {
                            // Table cell / row delimiter: double 0x07 ends row.
                            if (i + 1 < raw.length && raw[i + 1] == '\u0007') {
                                cleaned.append('\n')
                                i++
                            } else {
                                cleaned.append("  |  ")
                            }
                        }
                        '\u0001', '\u0002', '\u0003', '\u0004', '\u0005', '\u0006', '\u0008' -> Unit
                        else -> if (ch == '\n' || ch == '\t' || ch.code >= 0x20) {
                            cleaned.append(ch)
                        }
                    }
                }
            }
            i++
        }

        return cleaned.toString()
            .split('\n')
            .map { it.trimEnd() }
            .filter { it.isNotBlank() }
    }

    private fun parseRtf(rtf: String): List<String> {
        val out = StringBuilder()
        var i = 0
        var skipDepth = 0
        var depth = 0
        while (i < rtf.length) {
            when (val c = rtf[i]) {
                '{' -> {
                    depth++
                    if (rtf.startsWith("{\\*", i) ||
                        rtf.startsWith("{\\fonttbl", i) ||
                        rtf.startsWith("{\\colortbl", i) ||
                        rtf.startsWith("{\\stylesheet", i) ||
                        rtf.startsWith("{\\info", i)
                    ) {
                        if (skipDepth == 0) skipDepth = depth
                    }
                    i++
                }
                '}' -> {
                    if (skipDepth == depth) skipDepth = 0
                    depth--
                    i++
                }
                '\\' -> {
                    i++
                    if (i >= rtf.length) break
                    val next = rtf[i]
                    if (next == '\\' || next == '{' || next == '}') {
                        if (skipDepth == 0) out.append(next)
                        i++
                    } else if (next == '\'') {
                        if (i + 2 < rtf.length && skipDepth == 0) {
                            val hex = rtf.substring(i + 1, i + 3)
                            hex.toIntOrNull(16)?.let { out.append(it.toChar()) }
                        }
                        i += 3
                    } else {
                        val cmdStart = i
                        while (i < rtf.length && rtf[i].isLetter()) i++
                        val word = rtf.substring(cmdStart, i)
                        while (i < rtf.length && (rtf[i].isDigit() || rtf[i] == '-')) i++
                        if (i < rtf.length && rtf[i] == ' ') i++
                        if (skipDepth == 0) {
                            when (word) {
                                "par", "line" -> out.append('\n')
                                "tab" -> out.append('\t')
                            }
                        }
                    }
                }
                '\r', '\n' -> i++
                else -> {
                    if (skipDepth == 0) out.append(c)
                    i++
                }
            }
        }
        return out.toString().split('\n').map { it.trim() }.filter { it.isNotEmpty() }
    }

    private fun extractDocxXmlFallback(file: File): List<String> {
        var documentXml: String? = null
        ZipInputStream(file.inputStream().buffered()).use { zis ->
            var entry = zis.nextEntry
            while (entry != null) {
                if (entry.name.equals("word/document.xml", ignoreCase = true)) {
                    documentXml = zis.readBytes().toString(Charsets.UTF_8)
                    break
                }
                entry = zis.nextEntry
            }
        }
        val xml = documentXml ?: return emptyList()
        val paragraphs = mutableListOf<String>()
        val currentParagraph = StringBuilder()

        val factory = XmlPullParserFactory.newInstance().apply { isNamespaceAware = true }
        val parser = factory.newPullParser()
        parser.setInput(StringReader(xml))

        var event = parser.eventType
        while (event != XmlPullParser.END_DOCUMENT) {
            when (event) {
                XmlPullParser.START_TAG -> {
                    when (parser.name) {
                        "t" -> currentParagraph.append(parser.nextText())
                        "tab" -> currentParagraph.append('\t')
                        "br", "cr" -> currentParagraph.append('\n')
                    }
                }

                XmlPullParser.END_TAG -> {
                    if (parser.name == "p" || parser.name == "tr") {
                        val line = currentParagraph.toString().trim()
                        if (line.isNotEmpty()) {
                            paragraphs.add(line)
                        }
                        currentParagraph.setLength(0)
                    } else if (parser.name == "tc") {
                        if (currentParagraph.isNotEmpty()) {
                            currentParagraph.append("  |  ")
                        }
                    }
                }
            }
            event = parser.next()
        }
        val tail = currentParagraph.toString().trim()
        if (tail.isNotEmpty()) paragraphs.add(tail)
        return paragraphs
    }

    private fun stripHtmlIfNeeded(text: String): String {
        val trimmed = text.trimStart()
        return if (trimmed.startsWith("<html", ignoreCase = true) ||
            trimmed.startsWith("<!doctype", ignoreCase = true)
        ) {
            text.replace(Regex("<style[\\s\\S]*?</style>", RegexOption.IGNORE_CASE), "")
                .replace(Regex("<script[\\s\\S]*?</script>", RegexOption.IGNORE_CASE), "")
                .replace(Regex("<br\\s*/?>|</p>|</tr>|</div>|</h[1-6]>", RegexOption.IGNORE_CASE), "\n")
                .replace(Regex("<[^>]+>"), "")
                .replace("&nbsp;", " ")
                .replace("&amp;", "&")
                .replace("&lt;", "<")
                .replace("&gt;", ">")
        } else {
            text
        }
    }

    /**
     * Minimal OLE2 Compound Binary File reader for extracting named streams.
     */
    private class Ole2Reader(private val data: ByteArray) {
        private val buf = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN)
        private val sectorShift = (buf.getShort(30).toInt() and 0xFFFF).coerceIn(9, 12)
        private val sectorSize = 1 shl sectorShift
        private val miniSectorShift = (buf.getShort(32).toInt() and 0xFFFF).coerceIn(6, 9)
        private val miniSectorSize = 1 shl miniSectorShift
        private val dirStartSector = buf.getInt(48)
        private val miniStreamCutoff = buf.getInt(56).takeIf { it > 0 } ?: 4096
        private val miniFatStartSector = buf.getInt(60)
        private val difatStartSector = buf.getInt(68)
        private val difatSectorCount = buf.getInt(72)

        private val fat: IntArray by lazy { buildFat() }
        private val miniFat: IntArray by lazy { buildMiniFat() }
        private val directoryEntries: List<DirEntry> by lazy { parseDirectory() }
        private val miniStream: ByteArray by lazy {
            val root = directoryEntries.firstOrNull { it.type == 5 }
            if (root != null && root.startSector >= 0) {
                readFatChain(root.startSector, root.size.toInt())
            } else {
                ByteArray(0)
            }
        }

        private data class DirEntry(
            val name: String,
            val type: Int,
            val startSector: Int,
            val size: Long,
        )

        fun readStream(name: String): ByteArray? {
            val entry = directoryEntries.firstOrNull { it.name == name && it.type == 2 } ?: return null
            if (entry.size <= 0L || entry.startSector < 0) return null
            val targetSize = entry.size.coerceAtMost(64L * 1024L * 1024L).toInt()
            return if (entry.size < miniStreamCutoff && miniStream.isNotEmpty()) {
                readMiniChain(entry.startSector, targetSize)
            } else {
                readFatChain(entry.startSector, targetSize)
            }
        }

        private fun sectorOffset(sectorId: Int): Int = (sectorId + 1) * sectorSize

        private fun buildFat(): IntArray {
            val fatSectors = mutableListOf<Int>()
            for (i in 0 until 109) {
                val sec = buf.getInt(76 + i * 4)
                if (sec >= 0) fatSectors.add(sec)
            }

            var difatSec = difatStartSector
            var remainingDifat = difatSectorCount
            val intsPerSector = sectorSize / 4
            var guard = 0
            while (difatSec >= 0 && remainingDifat > 0 && guard++ < 512) {
                val off = sectorOffset(difatSec)
                if (off + sectorSize > data.size) break
                for (i in 0 until intsPerSector - 1) {
                    val sec = buf.getInt(off + i * 4)
                    if (sec >= 0) fatSectors.add(sec)
                }
                difatSec = buf.getInt(off + (intsPerSector - 1) * 4)
                remainingDifat--
            }

            val fatList = IntArray(fatSectors.size * intsPerSector) { -2 }
            for ((idx, sec) in fatSectors.withIndex()) {
                val off = sectorOffset(sec)
                if (off < 0 || off + sectorSize > data.size) continue
                for (j in 0 until intsPerSector) {
                    fatList[idx * intsPerSector + j] = buf.getInt(off + j * 4)
                }
            }
            return fatList
        }

        private fun buildMiniFat(): IntArray {
            if (miniFatStartSector < 0) return IntArray(0)
            val raw = readFatChain(miniFatStartSector, Int.MAX_VALUE)
            val miniBuf = ByteBuffer.wrap(raw).order(ByteOrder.LITTLE_ENDIAN)
            return IntArray(raw.size / 4) { idx -> miniBuf.getInt(idx * 4) }
        }

        private fun readFatChain(startSector: Int, maxBytes: Int): ByteArray {
            val chunks = mutableListOf<ByteArray>()
            var total = 0
            var sec = startSector
            var guard = 0
            val maxSteps = (data.size / sectorSize) + 4
            while (sec >= 0 && sec < fat.size && guard++ < maxSteps && total < maxBytes) {
                val off = sectorOffset(sec)
                if (off < 0 || off >= data.size) break
                val take = min(sectorSize, min(data.size - off, maxBytes - total))
                if (take <= 0) break
                chunks.add(data.copyOfRange(off, off + take))
                total += take
                val next = fat[sec]
                if (next == sec || next < 0) break
                sec = next
            }
            val result = ByteArray(total)
            var cursor = 0
            for (c in chunks) {
                System.arraycopy(c, 0, result, cursor, c.size)
                cursor += c.size
            }
            return result
        }

        private fun readMiniChain(startSector: Int, maxBytes: Int): ByteArray {
            val out = ByteArray(maxBytes)
            var cursor = 0
            var sec = startSector
            var guard = 0
            val maxSteps = (miniStream.size / miniSectorSize) + 4
            while (sec >= 0 && sec < miniFat.size && guard++ < maxSteps && cursor < maxBytes) {
                val off = sec * miniSectorSize
                if (off < 0 || off >= miniStream.size) break
                val take = min(miniSectorSize, min(miniStream.size - off, maxBytes - cursor))
                if (take <= 0) break
                System.arraycopy(miniStream, off, out, cursor, take)
                cursor += take
                val next = miniFat[sec]
                if (next == sec || next < 0) break
                sec = next
            }
            return if (cursor == maxBytes) out else out.copyOf(cursor)
        }

        private fun parseDirectory(): List<DirEntry> {
            if (dirStartSector < 0) return emptyList()
            val dirBytes = readFatChain(dirStartSector, 1024 * 1024)
            val dBuf = ByteBuffer.wrap(dirBytes).order(ByteOrder.LITTLE_ENDIAN)
            val entries = mutableListOf<DirEntry>()
            val count = dirBytes.size / 128
            for (i in 0 until count) {
                val base = i * 128
                val nameLenBytes = (dBuf.getShort(base + 64).toInt() and 0xFFFF).coerceIn(0, 64)
                val type = dirBytes[base + 66].toInt() and 0xFF
                if (type == 0 || nameLenBytes < 2) continue
                val strBytes = (nameLenBytes - 2).coerceAtLeast(0)
                val name = String(dirBytes, base, strBytes, Charsets.UTF_16LE)
                val startSec = dBuf.getInt(base + 116)
                val sizeLow = dBuf.getInt(base + 120).toLong() and 0xFFFFFFFFL
                entries.add(DirEntry(name, type, startSec, sizeLow))
            }
            return entries
        }
    }
}


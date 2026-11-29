package com.foliodoc.folio_doc.sharing

/**
 * Supported sharing destinations for direct document dispatch.
 */
enum class ShareTarget(
    val id: String,
    val displayName: String,
    val packageCandidates: List<String>,
) {
    WHATSAPP(
        id = "whatsapp",
        displayName = "WhatsApp",
        packageCandidates = listOf("com.whatsapp", "com.whatsapp.w4b"),
    ),
    MESSENGER(
        id = "messenger",
        displayName = "Messenger",
        packageCandidates = listOf("com.facebook.orca", "com.facebook.mlite"),
    ),
    TELEGRAM(
        id = "telegram",
        displayName = "Telegram",
        packageCandidates = listOf(
            "org.telegram.messenger",
            "org.telegram.messenger.web",
            "org.telegram.plus",
            "org.thunderdog.challegram",
        ),
    ),
    SYSTEM(
        id = "system",
        displayName = "More Apps",
        packageCandidates = emptyList(),
    );

    companion object {
        fun fromId(id: String?): ShareTarget =
            entries.firstOrNull { it.id == id?.lowercase() } ?: SYSTEM
    }
}


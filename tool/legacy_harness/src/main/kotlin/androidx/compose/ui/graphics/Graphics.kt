package androidx.compose.ui.graphics

/** Minimal JVM stand-in for androidx.compose.ui.graphics.Color (presence is all MediaStore needs). */
data class Color(val value: Long)

/** Minimal JVM stand-in for androidx.compose.ui.graphics.ImageBitmap. */
data class ImageBitmap(val id: String = "fake")

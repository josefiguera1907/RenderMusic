# yt-dlp android library and its JSON stack use reflection.
-keep class com.yausername.youtubedl_android.** { *; }
-keep class com.yausername.ffmpeg.** { *; }
-keep class com.fasterxml.jackson.** { *; }
-dontwarn com.fasterxml.jackson.**
-keepclassmembers class * {
    @com.fasterxml.jackson.annotation.* *;
}
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod, Exceptions

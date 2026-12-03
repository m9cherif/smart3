-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-keep class com.google.mlkit.vision.text.** { *; }

# Manifest-referenced provider used by the in-app updater.
-keep public class androidx.core.content.FileProvider { public *; }

# flutter_local_notifications serialises scheduled notifications with Gson
# reflection; without these keeps, release (R8) builds silently lose them.
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.** { *; }
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn sun.misc.**

# MiddleSchools release keep rules (problem 14).
# R8 minify + resource shrink are ON for release. These
# keeps cover the reflection/JNI-heavy SDKs whose classes
# are reached by name from native code or the platform:
# Flutter embedding, Firebase (push), RealtimeKit/WebRTC
# (calls) and the transcoder (low200 encode). Everything
# else is shrunk/obfuscated normally. Verify on a real
# phone before release: push, calls both ways, video
# upload encode.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class com.middleschools.app.** { *; }
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**
-keep class com.cloudflare.realtimekit.** { *; }
-keep class org.webrtc.** { *; }
-dontwarn org.webrtc.**
-keep class com.otaliastudios.transcoder.** { *; }
-dontwarn com.otaliastudios.transcoder.**
# Notification icon and launcher are referenced by name
# from Dart/Firebase metadata, never shrink them away.
-keep class **.R$* { *; }
-dontwarn com.google.android.play.core.**
-dontwarn java.lang.management.**
-keep class okhttp3.** { *; }
-dontwarn okhttp3.**
-keep class io.ktor.** { *; }
-dontwarn io.ktor.**
-keep class kotlinx.serialization.** { *; }
-dontwarn kotlinx.serialization.**
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*

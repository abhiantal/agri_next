# Razorpay Checkout & WebView bridge
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,JavascriptInterface
-dontwarn com.razorpay.**
-keep class com.razorpay.** { *; }
-optimizations !class/merging/vertical*,!class/merging/horizontal*
-keepclasseswithmembers class * {
    public void onPayment*(...);
}
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Flutter embedding & Play Core
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
-dontwarn com.google.android.play.core.**

# App classes
-keep class com.timechart.app.** { *; }

# Firebase Messaging / Core
-keepclassmembers class * {
    @androidx.annotation.Keep <methods>;
    @androidx.annotation.Keep <fields>;
}

# Flutter Local Notifications (Gson TypeToken reflection for scheduled payloads)
-keep class com.dexterous.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.TypeAdapter { *; }

# Video compress / mp4parser / transcoder reflection
-dontwarn com.otaliastudios.**
-keep class com.example.video_compress.** { *; }
-keep class com.otaliastudios.transcoder.** { *; }

# Plugins without bundled consumer ProGuard rules
-dontwarn org.bouncycastle.**
-dontwarn javax.annotation.**
-dontwarn javax.lang.model.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn com.google.j2objc.annotations.**
-dontwarn sun.misc.Unsafe
-keep class me.leolin.shortcutbadger.** { *; }
-keep class com.baseflow.geolocator.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }
-keep class com.powersync.** { *; }
-keep class com.powersync_core.** { *; }
-keep class org.sqlite.** { *; }

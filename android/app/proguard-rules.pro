# Keep Firebase ComponentRegistrar implementations & services used via reflection
-keep class com.google.firebase.** { *; }
-keepclassmembers class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}
-keepnames class com.google.firebase.components.ComponentRegistrar
-dontwarn com.google.firebase.**

# Keep Google Play Services / Tasks
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Keep Agora RTC Engine JNI classes
-keep class io.agora.** { *; }
-dontwarn io.agora.**

# Keep Flutter embedding & plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn com.google.android.play.core.**

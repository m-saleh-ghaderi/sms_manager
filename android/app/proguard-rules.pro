# Keep Flutter engine and plugin reflection entry points when R8 minification is enabled.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.example.sms_manager.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn com.google.android.play.core.**

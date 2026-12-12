# Flutter & plugin keep rules for R8 release minification
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# flutter_local_notifications (GSON serialization)
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

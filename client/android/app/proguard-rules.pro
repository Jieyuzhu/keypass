# Keep Flutter engine & generated plugin registrants
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep keypass native security bridge classes
-keep class io.github.jieyuzhu.keypass.** { *; }

# Keep AndroidX Biometric callbacks & CryptoObject
-keep class androidx.biometric.** { *; }
-keepclassmembers class androidx.biometric.** { *; }

# Flutter engine references optional Play Core deferred components
-dontwarn com.google.android.play.core.**

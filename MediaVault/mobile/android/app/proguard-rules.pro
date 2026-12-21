# Keep Flutter engine and plugin classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep MediaVault native Activity & channels
-keep class com.mediavault.app.** { *; }

# Keep AndroidX DocumentFile (SAF custom folder picker)
-keep class androidx.documentfile.** { *; }

# Keep Media3 / ExoPlayer classes used by video_player
-dontwarn com.google.android.exoplayer2.**
-keep class com.google.android.exoplayer2.** { *; }
-dontwarn androidx.media3.**
-keep class androidx.media3.** { *; }

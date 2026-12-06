# Flutter's own rules are added automatically; plugins ship their consumer rules.
# Keep annotations/signatures used by plugins via reflection.
-keepattributes Signature,*Annotation*
# Play Core (deferred components) classes referenced by the Flutter embedding but not used by LoopRun.
-dontwarn com.google.android.play.core.**

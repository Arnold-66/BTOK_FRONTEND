# Keep rules for the sign-language detection pipeline.
#
# MediaPipe Tasks and TensorFlow Lite are invoked from native (JNI) code, so R8
# cannot see their entry points and strips/renames them in release builds. The
# symptom without these rules: the engine throws during initialization and the
# camera preview never starts -- while the debug build (no shrinking) works fine.

# MediaPipe Tasks (JNI + protobuf reflection)
-keep class com.google.mediapipe.** { *; }
-dontwarn com.google.mediapipe.**

# Protobuf runtime used by MediaPipe task configs
-keep class com.google.protobuf.** { *; }
-dontwarn com.google.protobuf.**

# TensorFlow Lite (JNI)
-keep class org.tensorflow.** { *; }
-dontwarn org.tensorflow.**

# javax.annotation references from generated/proto code
-dontwarn javax.annotation.**

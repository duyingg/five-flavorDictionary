# ONNX Runtime JNI looks up Java constructors, fields and classes by their original
# signatures, including OnnxModelMetadata. R8 cannot infer these native references.
# https://onnxruntime.ai/docs/build/android.html
-keep class ai.onnxruntime.** { *; }

# Suppress R8 missing-class warnings for optional ML Kit non-Latin text
# recognition script modules referenced by google_mlkit_text_recognition.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Reglas R8 para el release de Tiqo.

# Motor de Flutter y registro de plugins.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.embedding.** { *; }

# Flutter referencia Play Core (componentes diferidos) aunque no se use.
-dontwarn com.google.android.play.core.**

# Clases nativas llamadas por JNI (pdfrx y otros plugins con codigo nativo).
-keepclasseswithmembernames class * {
    native <methods>;
}

# Plugins usados (file_picker, wakelock_plus, path_provider).
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class dev.fluttercommunity.plus.wakelock.** { *; }
-keep class io.flutter.plugins.pathprovider.** { *; }
-dontwarn org.slf4j.**

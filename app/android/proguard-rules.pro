# C++ reaches these classes through JNI by name, which R8 cannot see: our own Kotlin classes and
# Qt's Java side.
-keep class com.goldenphasmid.ikonika.** { *; }
-keep class org.qtproject.qt.** { *; }
-keepclasseswithmembernames class * {
    native <methods>;
}

# ML Kit lists its registrars in the manifest and Firebase creates them through reflection.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}

# Shrinking is what shortens startup; renaming would only make crash reports harder to read.
-dontobfuscate

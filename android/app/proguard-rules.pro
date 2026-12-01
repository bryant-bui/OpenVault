# Preserve Kotlinx Serialization classes & serializers
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
-dontnote kotlinx.serialization.AnnotationsKt

-keepclassmembers class kotlinx.serialization.json.** {
    *** Companion;
}
-keepclasseswithmembers class kotlinx.serialization.json.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class io.openvault.app.**$$serializer { *; }
-keepclassmembers class io.openvault.app.** {
    *** Companion;
}
-keepclasseswithmembers class io.openvault.app.** {
    kotlinx.serialization.KSerializer serializer(...);
}

# Preserve BouncyCastle Argon2 classes
-keep class org.bouncycastle.crypto.generators.Argon2BytesGenerator { *; }
-keep class org.bouncycastle.crypto.params.Argon2Parameters** { *; }

# SQLCipher (audit M-AN-4): native-backed SupportSQLiteOpenHelper implementation.
-keep class net.sqlcipher.** { *; }
-keep class net.zetetic.** { *; }

# EncryptedSharedPreferences / Tink (audit M-AN-5).
-keep class androidx.security.crypto.** { *; }
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.errorprone.annotations.Immutable

# WorkManager initializes via androidx.startup and Room instantiates
# androidx.work.impl.WorkDatabase_Impl reflectively (no-arg constructor).
# Without these keeps, R8 in the release build strips/obfuscates that
# constructor and the app crashes on launch with:
#   NoSuchMethodException: androidx.work.impl.WorkDatabase_Impl.<init> []
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.ListenableWorker {
    <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class io.openvault.app.security.WatchtowerScanWorker { *; }
-dontwarn androidx.work.**
-dontwarn androidx.room.**

# Room / WorkManager / AndroidX Startup (prevents WorkDatabase instantiation crash under R8)
-keep class * extends androidx.room.RoomDatabase {
    void <init>();
}
-keep class androidx.work.impl.WorkDatabase_Impl {
    <init>();
}
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class * extends androidx.startup.Initializer {
    <init>();
}

# flutter_local_notifications & Gson deserialization
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# Home screen widget provider
-keep class work.highbridge.pettracker.PetTrackerWidgetProvider { *; }

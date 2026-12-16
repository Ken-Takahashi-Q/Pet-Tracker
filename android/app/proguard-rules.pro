# WorkManager uses Room reflection to load its generated database implementation.
# Keep the implementation class, constructor, schema methods and related metadata.
-keep class androidx.work.impl.WorkDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.model.** { *; }
-keep class androidx.room.** { *; }
-keep class androidx.sqlite.** { *; }

# AndroidX Startup discovers Initializer implementations from manifest metadata.
-keep class * extends androidx.startup.Initializer { *; }
-keep class androidx.startup.** { *; }

# Keep custom workers and their constructors for WorkManager reflection.
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}

# flutter_local_notifications & Gson deserialization.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# Home screen widget provider.
-keep class work.highbridge.pettracker.PetTrackerWidgetProvider { *; }

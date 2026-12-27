# Keep WorkManager and Room Database classes for reflection
-keep class androidx.work.** { *; }
-keep class * extends androidx.room.RoomDatabase
-keep class * extends androidx.sqlite.db.SupportSQLiteOpenHelper
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.startup.** { *; }

# Keep app MainActivity & Home Widgets
-keep class com.myfinance.myfinance.** { *; }
-keep class es.antonborri.home_widget.** { *; }

# Keep flutter_local_notifications & Gson serialization
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# Keep flutter_secure_storage & Tink crypto
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.google.crypto.tink.** { *; }

# Keep AndroidX Biometric (local_auth) & SQLite JNI
-keep class androidx.biometric.** { *; }
-keep class org.sqlite.** { *; }

# SQLCipher keep rules
-keep class net.sqlcipher.** { *; }
-keep class net.sqlcipher.database.** { *; }
-keep class net.zetetic.** { *; }
-dontwarn net.sqlcipher.**
-dontwarn net.zetetic.**

# Keep PDF Generator & MainActivity
-keep class com.schoolresult.manager.school_result_manager.** { *; }

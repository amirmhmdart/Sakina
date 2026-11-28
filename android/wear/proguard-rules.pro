# Sakina watch: keep the prayer library intact (it's small) and silence notes about optional deps.
-keep class com.batoulapps.adhan2.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
-dontwarn com.google.j2objc.annotations.**

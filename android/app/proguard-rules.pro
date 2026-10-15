# ── Flutter Core ──────────────────────────────────────────────
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-dontwarn io.flutter.**

# ── App Entry Point ───────────────────────────────────────────
-keep class com.trippulse.triprank.MainActivity { *; }

# ── Annotations & Desugaring Attributes ────────────────────────
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses
-keepattributes EnclosingMethod
-dontwarn java.lang.invoke.**

# ── Keep classes annotated with @Keep ─────────────────────────
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep <methods>;
    @androidx.annotation.Keep <fields>;
}

# ── Kotlin & Coroutines ───────────────────────────────────────
-dontwarn kotlin.**
-dontwarn kotlinx.coroutines.**
-keepclassmembers class **$WhenMappings { <fields>; }

# ── Enums ─────────────────────────────────────────────────────
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# ── Gson & flutter_local_notifications (Fixes TypeToken Crash) ──
# Prevents R8 from stripping generic type signatures used by Gson TypeToken
-keep class * extends com.google.gson.reflect.TypeToken
-keepclassmembers class * extends com.google.gson.reflect.TypeToken { *; }
-keep class com.google.gson.** { *; }
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn sun.misc.**

# ── Third-party Don't Warns (AAR consumer rules handle keep) ──
# Firebase & Play Services bundle their own consumer-rules.pro inside AARs.
# We only suppress benign compiler warnings to allow R8 full obfuscation.
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**
-dontwarn com.google.firestore.**
-dontwarn com.google.android.play.core.**
-dontwarn com.revenuecat.purchases.**
-dontwarn com.android.billingclient.**
-dontwarn com.tekartik.sqflite.**
-dontwarn com.baseflow.**
-dontwarn com.google.maps.**

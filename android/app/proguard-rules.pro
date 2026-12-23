# ===========================================================================
# AGP baseline rules (copied from proguard-android.txt of AGP 8.7.3).
# The AGP default file is NOT reliably part of the merged R8 config in this
# project (Flutter's Gradle plugin rewrites `proguardFiles` for release), which
# caused JNI native methods to be renamed -> UnsatisfiedLinkError at launch
# (androidx.datastore.core.NativeSharedCounter). Keep these here explicitly.
# ===========================================================================
-dontoptimize
-keepattributes AnnotationDefault,EnclosingMethod,InnerClasses,RuntimeVisibleAnnotations,RuntimeVisibleParameterAnnotations,RuntimeVisibleTypeAnnotations,Signature
-keepclasseswithmembernames,includedescriptorclasses class * {
    native <methods>;
}
-keepclassmembers public class * extends android.view.View {
    void set*(***);
    *** get*();
}
-keepclassmembers class * extends android.app.Activity {
    public void *(android.view.View);
}
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class androidx.annotation.Keep
-keep @androidx.annotation.Keep class * { *; }
-keepclasseswithmembers class * { @androidx.annotation.Keep <methods>; }
-keepclasseswithmembers class * { @androidx.annotation.Keep <fields>; }
-keepclasseswithmembers class * { @androidx.annotation.Keep <init>(...); }
-dontwarn android.support.**
-dontwarn androidx.**

# for flutter_blue_plus
-keep class com.boskokg.flutter_blue_plus.** { *; }

# for flutter_blue
-keep class com.pauldemarco.flutter_blue.** { *; }

# for for zoom video sdk
-keep class us.zoom.**{*;}
-keep class com.zipow.**{*;}
-keep class us.zipow.**{*;}
-keep class us.zipow.**{*;}
-keep class org.webrtc.**{*;}
-keep class us.google.protobuf.**{*;}
-keep class com.google.crypto.tink.**{*;}
-keep class androidx.security.crypto.**{*;}

# Keep flutter_zoom_meeting plugin classes to prevent method channel crashes
# CRITICAL: These rules prevent FlutterZoomPlugin from being removed by ProGuard/R8
# The plugin has minifyEnabled=true in its build.gradle, so these rules are essential
-keep class com.zoualfkar.flutter_zoom.** { *; }
-keep class com.zoualfkar.flutter_zoom.FlutterZoomPlugin { *; }
-keep class com.zoualfkar.flutter_zoom.StatusStreamHandler { *; }
-keepclassmembers class com.zoualfkar.flutter_zoom.** { *; }
# Keep all constructors and methods - prevent removal during plugin's own minification
-keepclassmembers class com.zoualfkar.flutter_zoom.FlutterZoomPlugin {
    <init>(...);
    <methods>;
    <fields>;
    *;
}
# Keep the plugin class and all its dependencies - prevent obfuscation
-keep,allowobfuscation class com.zoualfkar.flutter_zoom.FlutterZoomPlugin
-keep,allowobfuscation class * extends com.zoualfkar.flutter_zoom.FlutterZoomPlugin
# Keep all FlutterPlugin implementations from the plugin
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin {
    <init>(...);
}
# Don't warn about missing classes from the plugin
-dontwarn com.zoualfkar.flutter_zoom.**

# for zalo
-keep class com.zing.zalo.**{ *; }
-keep enum com.zing.zalo.**{ *; }
-keep interface com.zing.zalo.**{ *; }

# Keep Flutter plugins that use method channels
# Mixpanel Flutter plugin
-keep class com.mixpanel.android.** { *; }
-keep class com.mixpanel.** { *; }
-keep class com.mixpanel.mixpanel_flutter.** { *; }
-dontwarn com.mixpanel.**

# Keep all Flutter plugin classes to prevent method channel failures.
# `io.flutter.plugins.*.**` = official plugins in sub-packages (sharedpreferences,
# urllauncher, imagepicker, camera, ...). GeneratedPluginRegistrant (directly in
# `io.flutter.plugins`) is excluded here but already has @Keep.
-keep class io.flutter.plugins.*.** { *; }
-keep class * implements io.flutter.plugin.common.PluginRegistry$Registrar { *; }
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin { *; }
-keep class * implements io.flutter.plugin.common.MethodCallHandler { *; }
-keep class * implements io.flutter.plugin.common.EventChannel$StreamHandler { *; }
-keep class * implements io.flutter.plugin.common.BinaryMessenger { *; }

# Keep Pigeon-generated classes for shared_preferences_android
# CRITICAL: These classes are generated at build time and must not be obfuscated or removed
-keep class dev.flutter.pigeon.** { *; }
-keep class dev.flutter.pigeon.shared_preferences_android.** { *; }
-keepclassmembers class dev.flutter.pigeon.shared_preferences_android.** {
    <methods>;
    <fields>;
    <init>(...);
    *;
}
-keepclassmembers class dev.flutter.pigeon.shared_preferences_android.SharedPreferencesApi {
    <methods>;
    <fields>;
    <init>(...);
    *;
}

# Keep shared_preferences_android plugin classes and all implementations
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class * extends io.flutter.embedding.engine.plugins.FlutterPlugin { *; }
-keep class * implements io.flutter.plugins.sharedpreferences.** { *; }
-keepclassmembers class io.flutter.plugins.sharedpreferences.** {
    <methods>;
    <fields>;
    <init>(...);
    *;
}

# Keep all Pigeon codec classes (used for serialization)
-keep class dev.flutter.pigeon.**$* { *; }
-keep interface dev.flutter.pigeon.** { *; }

# CRITICAL: Prevent Zoom plugin's minification from affecting shared_preferences_android
# The flutter_zoom_meeting plugin has minifyEnabled=true, which can affect other plugins
-dontwarn dev.flutter.pigeon.shared_preferences_android.**
-dontwarn io.flutter.plugins.sharedpreferences.**
# Ensure shared_preferences plugin is never removed or obfuscated
-keep,allowobfuscation,allowshrinking class io.flutter.plugins.sharedpreferences.** { *; }
-keep,allowobfuscation,allowshrinking class dev.flutter.pigeon.shared_preferences_android.** { *; }

# (Removed) `-keepclassmembers class * { public static final java.lang.String *; }`
# It matched every class in the app + all libraries, blocking obfuscation broadly.
# Channel names are compile-time constants inlined at the call site, so renaming
# the fields does not change the channel string sent to Flutter.

# ---------------------------------------------------------------------------
# Attributes: needed for Gson/generics, annotations, and readable crash traces
# ---------------------------------------------------------------------------
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod,Exceptions
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# ---------------------------------------------------------------------------
# Gson (R8 full mode is the default on AGP 8+, which strips generic signatures
# from TypeToken subclasses unless kept). Used by flutter_local_notifications
# for scheduled notifications and by the Zoom SDK.
# ---------------------------------------------------------------------------
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# flutter_local_notifications: models serialized with Gson into SharedPreferences
-keep class com.dexterous.** { *; }

# ---------------------------------------------------------------------------
# Local SDKs shipped as jar/aar in android/app/libs (no consumer rules inside)
# ---------------------------------------------------------------------------
# i-SENS glucose meter BLE SDK (iBLE.jar) — callbacks invoked from SDK internals
-keep class com.isens.** { *; }
-keep interface com.isens.** { *; }
-dontwarn com.isens.**
# VNPay merchant SDK (merchant-1.0.25.aar)
-keep class com.vnpay.** { *; }
-keep interface com.vnpay.** { *; }
-dontwarn com.vnpay.**

# Branch SDK reads the advertising id via reflection
-keep class com.google.android.gms.ads.identifier.AdvertisingIdClient { *; }
-keep class com.google.android.gms.ads.identifier.AdvertisingIdClient$Info { *; }

-dontwarn com.crashlytics.android.ndk.CrashlyticsNdk
-dontwarn com.google.android.exoplayer2.trackselection.TrackSelectionOverrides$Builder
-dontwarn com.google.android.exoplayer2.trackselection.TrackSelectionOverrides$TrackSelectionOverride
-dontwarn com.google.android.exoplayer2.trackselection.TrackSelectionOverrides
-dontwarn com.google.android.exoplayer2.TracksInfo
-dontwarn com.google.api.client.http.GenericUrl
-dontwarn com.google.api.client.http.HttpHeaders
-dontwarn com.google.api.client.http.HttpRequest
-dontwarn com.google.api.client.http.HttpRequestFactory
-dontwarn com.google.api.client.http.HttpResponse
-dontwarn com.google.api.client.http.HttpTransport
-dontwarn com.google.api.client.http.javanet.NetHttpTransport$Builder
-dontwarn com.google.api.client.http.javanet.NetHttpTransport
-dontwarn org.joda.time.Instant
-dontwarn coil.compose.SingletonAsyncImageKt
-dontwarn com.symbol.emdk.EMDKBase
-dontwarn com.symbol.emdk.EMDKManager$EMDKListener
-dontwarn com.symbol.emdk.EMDKManager$FEATURE_TYPE
-dontwarn com.symbol.emdk.EMDKManager$StatusData
-dontwarn com.symbol.emdk.EMDKManager$StatusListener
-dontwarn com.symbol.emdk.EMDKManager
-dontwarn com.symbol.emdk.EMDKResults$EXTENDED_STATUS_CODE
-dontwarn com.symbol.emdk.EMDKResults$STATUS_CODE
-dontwarn com.symbol.emdk.EMDKResults
-dontwarn com.symbol.emdk.ProfileManager$PROFILE_FLAG
-dontwarn com.symbol.emdk.ProfileManager
-dontwarn io.reactivex.rxjava3.android.schedulers.AndroidSchedulers
-dontwarn us.zoom.prism.R$attr
-dontwarn us.zoom.prism.R$color
-dontwarn us.zoom.prism.R$dimen
-dontwarn us.zoom.prism.R$drawable
-dontwarn us.zoom.prism.R$id
-dontwarn us.zoom.prism.R$layout
-dontwarn us.zoom.prism.R$plurals
-dontwarn us.zoom.prism.R$string
-dontwarn us.zoom.prism.R$style
-dontwarn us.zoom.prism.R$styleable
-dontwarn us.zoom.thirdparty.dialog.NoBrowserDialog
-dontwarn us.zoom.thirdparty.login.util.CustomTabsHelper
# Please add these rules to your existing keep rules in order to suppress warnings.
# This is generated automatically by the Android Gradle plugin.
-dontwarn com.microsoft.intune.mam.client.app.MAMComponents
-dontwarn com.microsoft.intune.mam.policy.AppPolicy
-dontwarn com.microsoft.intune.mam.policy.MAMEnrollmentManager
-dontwarn com.microsoft.intune.mam.policy.MAMServiceAuthenticationCallback
-dontwarn com.microsoft.intune.mam.policy.NotificationRestriction
-dontwarn com.zipow.cnthirdparty.cnlogin.model.CnLoginProxy
-dontwarn com.zoualfkar.flutter_zoom.FlutterZoomPlugin
-dontwarn javax.lang.model.element.Element
-dontwarn javax.lang.model.element.ExecutableElement
-dontwarn javax.lang.model.element.Name
-dontwarn javax.lang.model.element.TypeElement
-dontwarn javax.lang.model.type.TypeMirror
-dontwarn us.zoom.apm.apis.ApmIssue
-dontwarn us.zoom.apm.apis.IApmReporter
-dontwarn us.zoom.apm.apis.IssueType
-dontwarn us.zoom.apm.apis.ZoomHostService$ZoomInitializeListener
-dontwarn us.zoom.apm.apis.ZoomHostService
-dontwarn us.zoom.intunelib.AuthenticationCallback
-dontwarn us.zoom.intunelib.IIntuneLoginAssistant
-dontwarn us.zoom.intunelib.InTuneDownloadPolicyActivity
-dontwarn us.zoom.intunelib.InTuneWelcomeActivity
-dontwarn us.zoom.intunelib.MSALUtil
-dontwarn us.zoom.intunelib.ZmIntuneLoginManager
-dontwarn us.zoom.intunelib.ZmIntuneMamManager
-dontwarn us.zoom.thirdparty.login.LoginType
-dontwarn us.zoom.thirdparty.login.ThirdPartyLogin
-dontwarn us.zoom.thirdparty.login.ThirdPartyLoginFactory
-dontwarn us.zoom.thirdparty.login.sso.SsoUtil
-dontwarn xcrash.ICrashCallback
-dontwarn xcrash.XCrash$InitParameters
-dontwarn xcrash.XCrash

# R8 missing classes - optional dependencies from Zoom SDK and other libraries
# BlueParrott SDK (optional dependency)
-dontwarn com.blueparrott.blueparrottsdk.BPHeadset
-dontwarn com.blueparrott.blueparrottsdk.BPHeadsetListener
-dontwarn com.blueparrott.blueparrottsdk.BPSdk
-dontwarn com.blueparrott.blueparrottsdk.IBPHeadsetListener

# ExoPlayer (optional dependency)
-dontwarn com.google.android.exoplayer2.TracksInfo$TrackGroupInfo

# Gson (optional dependency)
-dontwarn com.google.gson.Strictness

# ML Kit Vision (optional dependency for Zoom SDK)
-dontwarn com.google.mlkit.vision.common.InputImage
-dontwarn com.google.mlkit.vision.text.Text$Line
-dontwarn com.google.mlkit.vision.text.Text$TextBlock
-dontwarn com.google.mlkit.vision.text.Text
-dontwarn com.google.mlkit.vision.text.TextRecognition
-dontwarn com.google.mlkit.vision.text.TextRecognizer
-dontwarn com.google.mlkit.vision.text.TextRecognizerOptionsInterface
-dontwarn com.google.mlkit.vision.text.latin.TextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.latin.TextRecognizerOptions

# ZXing (QR code library - optional dependency for Zoom SDK)
-dontwarn com.google.zxing.BarcodeFormat
-dontwarn com.google.zxing.Binarizer
-dontwarn com.google.zxing.BinaryBitmap
-dontwarn com.google.zxing.DecodeHintType
-dontwarn com.google.zxing.EncodeHintType
-dontwarn com.google.zxing.LuminanceSource
-dontwarn com.google.zxing.PlanarYUVLuminanceSource
-dontwarn com.google.zxing.RGBLuminanceSource
-dontwarn com.google.zxing.Reader
-dontwarn com.google.zxing.ReaderException
-dontwarn com.google.zxing.Result
-dontwarn com.google.zxing.ResultMetadataType
-dontwarn com.google.zxing.ResultPoint
-dontwarn com.google.zxing.ResultPointCallback
-dontwarn com.google.zxing.WriterException
-dontwarn com.google.zxing.common.BitMatrix
-dontwarn com.google.zxing.common.DecoderResult
-dontwarn com.google.zxing.common.DetectorResult
-dontwarn com.google.zxing.common.HybridBinarizer
-dontwarn com.google.zxing.qrcode.QRCodeReader
-dontwarn com.google.zxing.qrcode.QRCodeWriter
-dontwarn com.google.zxing.qrcode.decoder.Decoder
-dontwarn com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
-dontwarn com.google.zxing.qrcode.decoder.QRCodeDecoderMetaData
-dontwarn com.google.zxing.qrcode.detector.Detector

# Smart Refresh Layout (optional dependency for Zoom SDK)
-dontwarn com.scwang.smart.refresh.footer.ClassicsFooter
-dontwarn com.scwang.smart.refresh.layout.SmartRefreshLayout
-dontwarn com.scwang.smart.refresh.layout.api.RefreshFooter
-dontwarn com.scwang.smart.refresh.layout.api.RefreshLayout
-dontwarn com.scwang.smart.refresh.layout.listener.OnLoadMoreListener

# Retrofit (optional dependency for Zoom SDK)
-dontwarn retrofit2.Call
-dontwarn retrofit2.CallAdapter$Factory
-dontwarn retrofit2.CallAdapter
-dontwarn retrofit2.Callback
-dontwarn retrofit2.Converter$Factory
-dontwarn retrofit2.Converter
-dontwarn retrofit2.Response
-dontwarn retrofit2.Retrofit$Builder
-dontwarn retrofit2.Retrofit
-dontwarn retrofit2.adapter.rxjava3.RxJava3CallAdapterFactory
-dontwarn retrofit2.http.Body
-dontwarn retrofit2.http.Header
-dontwarn retrofit2.http.POST

# Media3 (for updated ExoPlayer)
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.exoplayer.**

# Additional optimizations for bundle size reduction
-optimizationpasses 5
-dontusemixedcaseclassnames
-dontskipnonpubliclibraryclasses
-verbose

# Remove logging in release builds
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
}

# Aggressive optimization
-optimizations !code/simplification/arithmetic,!code/simplification/cast,!field/*,!class/merging/*
-allowaccessmodification
-repackageclasses ''
# ---------------------------------------------------------------------------
# R8 missing classes surfaced after enabling minify (Dec 2026).
# These are OPTIONAL dependencies referenced by SDKs but never packaged in the
# app (mostly Zoom SDK UI modules + OkHttp TLS providers). They were already
# absent before R8 was enabled, so -dontwarn does not change runtime behavior.
# ---------------------------------------------------------------------------
# Zoom SDK optional UI stacks
-dontwarn androidx.compose.**
-dontwarn androidx.constraintlayout.compose.**
-dontwarn androidx.navigation.**
-dontwarn androidx.lifecycle.compose.**
-dontwarn androidx.activity.compose.**
-dontwarn androidx.car.app.**
-dontwarn androidx.biometric.**
-dontwarn com.google.zxing.**
# Provided by the device at runtime (Jetpack WindowManager)
-dontwarn androidx.window.extensions.**
-dontwarn androidx.window.sidecar.**
# OkHttp optional TLS providers
-dontwarn org.bouncycastle.jsse.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**

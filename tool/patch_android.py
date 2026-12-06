#!/usr/bin/env python3
"""flutter create yaratgan android/ papkasini MIVO uchun sozlaydi (idempotent).

- AndroidManifest.xml: nom "MIVO", ruxsatlar, backup o'chirilgan, https queries
- minSdk 23 (record / firebase talabi)
- android/app/google-services.json mavjud bo'lsa, Google Services pluginini ulaydi
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent
android = root / "android"
if not android.is_dir():
    sys.exit("android/ papkasi yo'q. Avval: bash tool/setup_android.sh")

MANIFEST = """<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <application
        android:label="MIVO"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher"
        android:allowBackup="false"
        android:usesCleartextTraffic="false">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:taskAffinity=""
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <meta-data
                android:name="io.flutter.embedding.android.NormalTheme"
                android:resource="@style/NormalTheme"/>
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <meta-data android:name="flutterEmbedding" android:value="2"/>
    </application>
    <queries>
        <intent>
            <action android:name="android.intent.action.PROCESS_TEXT"/>
            <data android:mimeType="text/plain"/>
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW"/>
            <data android:scheme="https"/>
        </intent>
    </queries>
</manifest>
"""

(android / "app/src/main/AndroidManifest.xml").write_text(MANIFEST)
print("AndroidManifest.xml yangilandi")


def find(*names):
    for n in names:
        p = android / n
        if p.exists():
            return p
    return None


app_gradle = find("app/build.gradle.kts", "app/build.gradle")
if app_gradle is None:
    sys.exit("android/app/build.gradle(.kts) topilmadi")

text = app_gradle.read_text()
new = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", text)
new = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23", new)
if new != text:
    app_gradle.write_text(new)
    print("minSdk = 23 qilindi")
text = new

# ---- Plagin modullari uchun compileSdk 36 (eski plaginlar 34 ga kompilyatsiya qilinadi) ----
root_gradle = find("build.gradle.kts", "build.gradle")
if root_gradle is not None:
    rg = root_gradle.read_text()
    if "MIVO_COMPILE_SDK" not in rg:
        if root_gradle.suffix == ".kts":
            rg += """
// MIVO_COMPILE_SDK: barcha plagin modullarini compileSdk 36 ga ko'taradi
subprojects {
    if (!state.executed) {
        afterEvaluate {
            extensions.findByName("android")?.withGroovyBuilder {
                "compileSdkVersion"(36)
            }
        }
    }
}
"""
        else:
            rg += """
// MIVO_COMPILE_SDK: barcha plagin modullarini compileSdk 36 ga ko'taradi
subprojects {
    if (!state.executed) {
        afterEvaluate { p ->
            if (p.hasProperty('android')) {
                p.android { compileSdkVersion 36 }
            }
        }
    }
}
"""
        root_gradle.write_text(rg)
        print("compileSdk 36 bloki qo'shildi")

# ---- Google Services (FCM) ----
if (android / "app/google-services.json").exists():
    settings = find("settings.gradle.kts", "settings.gradle")
    if settings is None:
        print("OGOHLANTIRISH: settings.gradle topilmadi; Google Services'ni qo'lda ulang (README).")
    else:
        s = settings.read_text()
        if "com.google.gms.google-services" not in s:
            def add_settings(m):
                line = m.group(0)
                if '"' in line:
                    extra = '    id("com.google.gms.google-services") version "4.4.2" apply false'
                else:
                    extra = "    id 'com.google.gms.google-services' version '4.4.2' apply false"
                return line + "\n" + extra
            s2 = re.sub(r'^\s*id\s*\(?\s*["\']com\.android\.application["\'].*$', add_settings, s, count=1, flags=re.M)
            if s2 == s:
                print("OGOHLANTIRISH: settings.gradle'da plugins bloki topilmadi; README'dagi qo'lda ulashni bajaring.")
            else:
                settings.write_text(s2)
                a = app_gradle.read_text()
                if "com.google.gms.google-services" not in a:
                    def add_app(m):
                        line = m.group(0)
                        return line + "\n" + ('    id("com.google.gms.google-services")' if '"' in line
                                              else "    id 'com.google.gms.google-services'")
                    a2 = re.sub(r'^\s*id\s*\(?\s*["\']com\.android\.application["\'].*$', add_app, a, count=1, flags=re.M)
                    app_gradle.write_text(a2)
                print("Google Services plugini ulandi")
else:
    print("google-services.json yo'q: push bildirishnomalar o'chiq bo'ladi (ilova ishlayveradi).")

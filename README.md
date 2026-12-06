# MIVO — Flutter + Supabase messenjeri

MIVO — mustaqil (Telegram'ga bog'lanmagan) real vaqtli messenjer. Flutter (Material 3) mobil ilovasi
va Supabase backend (PostgreSQL, Auth, Realtime, Storage, RLS) ustiga qurilgan. Nom, logotip va dizayn
original; Telegram kabi qulaylik va xatti-harakatlarga intilgan, lekin uning brend aktivlari nusxalanmagan.

> **Muhim holat:** kod yozilgan, lekin yaratilgan muhitda Flutter SDK bo'lmagani uchun **hali bir marta ham
> kompilyatsiya qilinmagan va qurilmada sinalmagan**. Birinchi ishga tushirishda `flutter analyze`
> ba'zi kichik xatolar chiqarishi mumkin — pastdagi "Birinchi ishga tushirish" bo'limiga qarang.

## 1. Talablar

- Flutter **3.27 yoki yangiroq** (Dart 3.6+), Android Studio / Android SDK, JDK 21
- Supabase loyihasi (bepul tarif yetadi)
- Telefon OTP uchun SMS provayderi hisobi (Twilio, MessageBird, Vonage yoki Textlocal)
- (Ixtiyoriy, push uchun) Firebase loyihasi

## 2. Supabase sozlash

1. [supabase.com](https://supabase.com) da loyiha yarating.
2. **SQL Editor**da migratsiyalarni **tartib bilan** ishga tushiring:
   `0001_schema.sql` → `0002_rls.sql` → `0003_rpcs_and_policies.sql` → `0004_groups_media_push_privacy.sql`
   → `0005_realtime_attachments.sql` → `0006_security_hardening.sql`
3. **Authentication → Providers → Phone**: yoqing va SMS provayderingiz kalitlarini kiriting.
   Sinov uchun Supabase'da "test phone numbers" (qat'iy OTP bilan) ham bor. Provayder bo'lmasa kod
   yuborish xato beradi — ilova hech qachon soxta kirishni ko'rsatmaydi.
4. **Project Settings → API**: Project URL va **anon** kalitini oling (service_role kaliti ilovaga **hech qachon** qo'yilmaydi).
5. **Database → Replication**: `messages`, `message_attachments`, `message_reactions`, `conversation_members`,
   `conversations`, `user_presence` jadvallari `supabase_realtime` nashrida bo'lishi kerak (migratsiyalar qo'shadi).
6. Edge funksiyalar (Supabase CLI bilan: `supabase login`, `supabase link --project-ref <ref>`):
   ```bash
   supabase functions deploy delete-account          # hisobni o'chirish
   supabase functions deploy send-push --no-verify-jwt   # push (pastga qarang)
   ```

## 3. Push bildirishnomalar (Firebase) — ixtiyoriy

Push bo'lmasa ham ilova to'liq ishlaydi (Sozlamalar → Notifications'da "not configured" ko'rinadi).

1. Firebase konsolida loyiha yarating, Android ilova qo'shing. Paket nomi: `com.mivo.mivo_messenger`
   (yoki `flutter create` da tanlaganingiz).
2. `google-services.json` ni `android/app/` ga qo'ying. `bash tool/setup_android.sh` (yoki
   `python3 tool/patch_android.py`) Google Services pluginini avtomatik ulaydi.
3. Firebase → Project settings → Service accounts → **Generate new private key** (JSON).
4. Supabase'ga sirlarni qo'shing:
   ```bash
   supabase secrets set FCM_SERVICE_ACCOUNT='<JSON mazmuni>'
   supabase secrets set PUSH_WEBHOOK_SECRET='<uzun tasodifiy qator>'
   ```
5. Supabase Dashboard → **Database → Webhooks → Create**: jadval `messages`, hodisa `INSERT`,
   turi *Supabase Edge Functions* → `send-push`, sarlavha `x-webhook-secret: <yuqoridagi qiymat>`.

## 4. Android papkasini yaratish va sozlash

Repoda `lib/`, `supabase/`, `test/`, `assets/` bor; `android/` papkasini Flutter yaratadi:

```bash
bash tool/setup_android.sh
```

Skript: `flutter create` ni ishga tushiradi (mavjud kodni zaxiralab, qaytaradi), `AndroidManifest.xml` ni
MIVO uchun yozadi (nom "MIVO", INTERNET / RECORD_AUDIO / POST_NOTIFICATIONS, `allowBackup=false`),
`minSdk` ni 23 qiladi va (agar `google-services.json` bor bo'lsa) Google Services'ni ulaydi, so'ng `flutter pub get`.

## 5. Ishga tushirish

```bash
cp .env.example .env       # SUPABASE_URL va SUPABASE_ANON_KEY ni to'ldiring
flutter run --dart-define-from-file=.env
```

### Birinchi ishga tushirish (kod hali kompilyatsiya qilinmagan!)

```bash
flutter pub get
dart format lib test
flutter analyze            # chiqqan xatolarni tuzating
flutter test               # birlik testlari (validatorlar, modellar, o'qilganlik holati)
```

Paket versiyalari o'zgargan bo'lsa (ayniqsa `emoji_picker_flutter`, `record`, `audioplayers`),
`flutter analyze` aniq qaysi qatorda moslashtirish kerakligini ko'rsatadi.

## 6. APK qurish

**Debug** (tez sinov):
```bash
flutter build apk --debug --dart-define-from-file=.env
# natija: build/app/outputs/flutter-apk/app-debug.apk
```

**Release** (telefoningizga o'rnatish uchun):
```bash
flutter build apk --release --dart-define-from-file=.env
# natija: build/app/outputs/flutter-apk/app-release.apk
```
Imzo sozlanmasa release APK debug kalit bilan imzolanadi — shaxsiy o'rnatish uchun yetadi, lekin
Play Market uchun yaroqsiz. O'z kalitingiz bilan imzolash:
```bash
keytool -genkey -v -keystore ~/mivo-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias mivo
```
`android/key.properties` (git'ga **qo'shmang**, `.gitignore`da bor):
```
storePassword=...
keyPassword=...
keyAlias=mivo
storeFile=/yo'l/mivo-release.jks
```
va `android/app/build.gradle(.kts)` da `signingConfigs.release` ni shu fayldan o'qing
([Flutter hujjati](https://docs.flutter.dev/deployment/android#sign-the-app)). Play Market uchun `flutter build appbundle`.

Telefonga o'rnatish: APK'ni o'tkazing va "noma'lum manbalardan o'rnatish"ga ruxsat bering, yoki
`flutter install` / `adb install build/app/outputs/flutter-apk/app-release.apk`.

## 7. Logotip va nomni almashtirish

- **Ilova ichidagi logotip:** kvadrat PNG'ni `assets/images/logo.png` ga qo'ying (512×512+). Boshqa hech narsa o'zgarmaydi;
  fayl bo'lmaguncha o'rnini bosuvchi belgi chiziladi.
- **Launcher ikonkasi:** `logo.png` qo'yilgach `dart run flutter_launcher_icons`.
- **Ilova ichidagi nom:** `lib/core/config/app_config.dart` → `appName`.
- **Telefondagi nom:** `android/app/src/main/AndroidManifest.xml` → `android:label` (va `tool/patch_android.py` dagi `MANIFEST`).

## 8. Amalga oshirilgan funksiyalar

- **Kirish:** telefon raqami + haqiqiy SMS OTP, qayta yuborish va 60 soniyalik hisoblagich, chiqish, hisobni o'chirish
  (Edge funksiya), sessiya Android Keystore'da saqlanadi.
- **Profil:** ism, username (real vaqtda bandligini tekshirish), bio, avatar yuklash, tahrirlash.
- **Chatlar ro'yxati:** oxirgi xabar, vaqt, o'qilmaganlar soni, onlayn nuqta, qidiruv, qadash, arxivlash, ovozsiz qilish,
  surib qadash/arxivlash, pull-to-refresh, skeleton, bo'sh/xato holatlari, realtime yangilanish.
- **Shaxsiy va guruh chat:** matn, rasm, video, fayl, ovozli xabar (yozish/ijro), javob berish (surib ham), tahrirlash,
  hamma uchun o'chirish, reaksiyalar, emoji paneli, yozmoqda belgisi, yuborildi/yetkazildi/o'qildi belgilari,
  sana ajratgichlari, ketma-ket xabarlarni guruhlash, sahifalash, "pastga" tugmasi, rasm/video ko'rish, fayl ochish,
  xabarga shikoyat, realtime qayta ulanish va dublikatsiz sinxronlash.
- **Guruhlar:** yaratish, nom/tavsif/avatar, a'zo qo'shish/chiqarish, bir nechta admin, egasi ruxsatlari,
  "faqat adminlar yozadi", guruhdan chiqish (egasi chiqsa egalik o'tadi).
- **Kontaktlar:** username/ism bo'yicha qidiruv, profil ko'rinishi, kontakt qo'shish/o'chirish, bloklash/blokdan chiqarish, shikoyat.
- **Sozlamalar:** Account, Privacy (onlayn holat, avatar ko'rinishi: hamma/kontaktlar/hech kim), Notifications, Chat (matn o'lchami),
  Appearance (yorug'/qorong'i/tizim + aksent rang), Language, Storage (kesh tozalash), Help, About, Blocked users.
- **Backend:** 11 ta jadval + qo'shimchalar, RLS barcha jadvallarda, ustun darajasidagi huquqlar, trigger va RPC'lar,
  xabar/shikoyat tezlik cheklovi, shaxsiy storage (faqat imzolangan URL), fayl turi/hajmi tekshiruvi (50 MB).

## 9. Qo'shimcha tashqi sozlashni talab qiladiganlar

| Narsa | Nima kerak |
|---|---|
| SMS OTP | Supabase'da Phone provayder + SMS provayder (Twilio va h.k.) hisobi |
| Push | Firebase loyihasi, `google-services.json`, FCM service account, DB webhook (3-bo'lim) |
| Hisobni o'chirish | `delete-account` Edge funksiyasini deploy qilish |
| Play Market | Release imzo kaliti va `appbundle` |

## 10. Xavfsizlik: server himoyasi va end-to-end shifrlash farqi

MIVO **server tomonidan himoyalangan** (*server-protected*), **end-to-end shifrlangan EMAS**.

- **Server himoyasi (MIVO'da bor):** trafik TLS bilan shifrlanadi, ma'lumotlar bazasida RLS foydalanuvchilarni bir-biridan ajratadi,
  fayllar shaxsiy omborda. Lekin xabarlar serverda **ochiq matn** ko'rinishida saqlanadi — Supabase loyihasi egasi (yoki bazaga
  kirish huquqi bor kishi) ularni o'qiy oladi.
- **End-to-end shifrlash (Signal/Telegram "secret chat"):** xabar qurilmada shifrlanadi, faqat qabul qiluvchi ochadi; server hech qachon o'qiy olmaydi.
  Bu uchun kalit almashinuvi, qurilma kalitlari va ko'p qurilmalarni boshqarish kerak — keyingi bosqich uchun mo'ljallangan, hozir yo'q.

Boshqa cheklovlar:
- "Yozmoqda…" belgisi umumiy broadcast kanal orqali ketadi (suhbat UUID'sini bilgan kishi uni tinglashi mumkin; xabar mazmuni emas).
- Hisob o'chirilganda uning yuborgan xabarlari ham o'chadi; chat-media'dagi fayllari to'liq tozalanmasligi mumkin.
- Telefon raqamlari bazada saqlanadi, lekin mijozlarga RLS/ustun huquqi orqali ochilmaydi.
- OTP tezlik cheklovi Supabase tomonida; qo'shimcha CAPTCHA/anti-abuse yo'q.
- Moderatsiya paneli yo'q: shikoyatlar `reports` jadvaliga tushadi, ularni Supabase dashboard orqali ko'rasiz.

## 11. Telegram bilan solishtirganda hozircha YO'Q narsalar

Ovozli/video qo'ng'iroqlar (tugmalar "kelajak funksiyasi" deydi), kanallar, secret chat (E2EE), stikerlar/GIF/animatsion emoji,
botlar, story'lar, xabarni forward qilish, "faqat o'zim uchun o'chirish", chat ichida qidiruv, xabarni qadash, so'rovnomalar,
geolokatsiya, bir nechta akkaunt, kontaktlarni telefon daftaridan sinxronlash, til tarjimalari (faqat inglizcha), o'chadigan xabarlar,
katta fayl (>50 MB) va fon yuklash. Ular alohida bosqichlar sifatida qo'shilishi mumkin.

## 12. Loyiha tuzilishi

```
lib/
  core/        config, models, services, repositories, theme, utils, widgets, navigation
  features/    splash, onboarding, auth, home, chats, messages (+media), contacts, profile, groups, settings
supabase/      migrations/0001..0006, functions/{delete-account, send-push}
assets/        images/ (logo.png), icons/, fonts/
test/          validators_test.dart, models_test.dart
tool/          setup_android.sh, patch_android.py
```

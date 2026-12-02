# Avtoİcma

Azərbaycan dilində Flutter tətbiqi və öz serveri. Android və iOS eyni hesabları və məlumatları istifadə edir.

## Android sınağı

Hazır quraşdırma faylı dist/AvtoIcma-Android.apk yolundadır. Bu APK sınaq açarı ilə imzalanıb. 1.0.2 paketində lokal server ünvanı yoxdur və istifadəçi ekranlarında server ayarı göstərilmir. Backend yerləşdirildikdən sonra CARCLUB_API_URL yığılma parametri ilə HTTPS ünvanı verilməlidir. Backend sazlanana qədər bu paketdə giriş və qeydiyyat xidməti əlçatan deyil.

Lokal inkişaf üçün serveri başladıb APK-ni ayrıca `--dart-define=CARCLUB_API_URL=http://<kompüterin-IP-si>:8787` parametri ilə yığmaq olar. Əvvəlki versiyaların telefonda saxladığı endpoint yeni yığılma ünvanını əvəz etmir.

Serveri yenidən başlatmaq üçün layihənin əsas qovluğunda:

    powershell -NoProfile -ExecutionPolicy Bypass -File .\start-local.ps1

Node.js 24 və ya daha yeni versiya lazımdır. Skript terminalda Wi-Fi ünvanlarını göstərir. Windows Firewall yerli girişə mane olarsa Windows-da Node.js üçün yalnız şəxsi şəbəkədə icazə ver və ya TCP 8787 üçün yalnız Private profilində, LocalSubnet ünvanları ilə məhdudlaşdırılmış qayda yarat. HTTP girişi tətbiq daxilində yalnız yerli ünvanlar üçün aktivdir.

İlk istifadədə öz adın, soyadın və ən azı 8 simvollu şifrə ilə hesab yarat. Eyni ad-soyad cütü həmin serverdə bir giriş hesabına aiddir. Profildə görünən adı sonradan dəyişmək olar; girişdə qeydiyyat zamanı istifadə etdiyin ad və soyad qalır.

## Mövcud bölmələr

- Lentdə nasazlıq, ümumi paylaşım, bəyənmə və şərhlər. Klub xəbərlərini yalnız klub üzvləri görür.
- Klub yaratmaq, qoşulmaq, üzv siyahısı, klub söhbəti, görüşlər və klub paylaşımları.
- Klub və şəxsi mesajlarda mətn, cavab, foto, video, səsli mesaj və cari konum. Mesaja uzun basaraq cavab, silmə və ya şikayət menyusunu aç.
- Foto telefonun özündə JPEG formatına sıxılır və 1 MB həddi keçmir. Video göndəriş həddi 20 MB-dır. Eyni hədlər serverdə də yoxlanılır.
- Foto/video hekayələri 24 saat göstərilir. Məkan adı könüllüdür. Hekayədən müəllifə şəxsi mesaj göndərmək mümkündür.
- Ehtiyat hissələri və usta elanları, kateqoriya və axtarış, şəxsi mesajla əlaqə.
- Profil şəkli, bio, avtomobil və şəhər. Paylaşım və profil üçün şikayət, istifadəçini bloklama.

## Server və bildirişlər

Server mənbəyi server/ qovluğundadır. Node.js-in SQLite modulundan istifadə edir. Hesablar və paylaşımlar server/data/community.sqlite faylında, media server/data/media/ qovluğunda saxlanır. Lokal testlər təzə müvəqqəti verilənlər bazası yaradır. Şifrələr təsadüfi salt ilə scrypt edilir. Tokenlər serverdə hash kimi, telefonda qorunan yaddaşda saxlanır.

Görüş yaratmağı server yalnız klub admininə icazə verir. Bildiriş görüş elanı zamanı klub üzvlərinə yazılır. Tətbiq açıqkən canlı bağlantı ilə görünür. Tətbiq bağlı olanda cihaz bildirişi üçün Firebase Cloud Messaging və iOS üçün APNs hesab sazlaması lazımdır.

- Serverdə FCM_SERVICE_ACCOUNT_FILE dəyişəninə Firebase servis hesabı JSON-unun yolu verilir. Açarı mobil paketə və mənbə koduna əlavə etmə.
- Mobil buraxılışda FCM_PROJECT_ID, FCM_API_KEY, FCM_SENDER_ID, FCM_ANDROID_APP_ID və FCM_IOS_APP_ID build dəyişənləri verilir. Platformalara ayrıca API açarı varsa FCM_ANDROID_API_KEY və FCM_IOS_API_KEY də dəstəklənir.
- iOS Xcode Runner hədəfində Push Notifications capability-ni və uyğun Apple provisioning profilini aktivləşdir. ios/Runner/Push.entitlements konfiqurasiya nümunəsidir. Firebase layihəsinə APNs açarı əlavə et.
- İnternetdən istifadə üçün serveri HTTPS reverse proxy arxasında yerləşdir, DATA_DIR üçün qalıcı disk ayır və yedəklə. Server Dockerfile ilə də yığıla bilər. Server media sorğularında byte-range istifadə edir. Proxy-də 20 MB sorğu gövdəsinə və SSE canlı bağlantısına icazə ver.

## Yığma və test

Layihənin əsas qovluğunda:

    flutter pub get
    flutter analyze
    flutter test
    npm --prefix server test

Android:

    flutter build apk --release --dart-define=CARCLUB_API_URL=https://api.example.com

Android buraxılışı üçün real yükləmə imzası ayrıca sazlanmalıdır. Test APK-sı Android debug açarı ilə imzalanır.

iOS üçün layihəni Mac-da aç, Xcode-da Runner üçün Apple Developer Team seç və:

    flutter pub get
    flutter build ipa --release --dart-define=CARCLUB_API_URL=https://api.example.com

iOS layihəsinin minimum hədəfi 15.0-dır. Windows-da imzalanmış IPA yığılmır. CocoaPods sazlaması ios/Podfile faylındadır.

Giriş və qeydiyyatda Avtoİcma loqosu istifadə olunur. Kataloqdakı Elantra fotoşəkli tətbiq üçün ImageGen ilə yaradılmış nümunədir. Poppins şrift lisenziyası fonts/OFL.txt faylındadır.

## 1.0.1 dizayn yenilənməsi

Media seçimləri ikonlu kartlara, hekayə siyahısı foto önbaxışlarına keçirilib. Paylaşım, klub, elan, profil və görüş formaları ortaq geniş redaktor görünüşündən istifadə edir. Sıxılma haqqında texniki mətnlər menyudan çıxarılıb; 1 MB foto və 20 MB video hədləri qüvvədədir.

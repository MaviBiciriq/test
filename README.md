# Poly FPS

Godot ile geliştirilen, Android odaklı bir 3D çok oyunculu oyun prototipi.

## Proje yapısı

Godot projesi `fps/` klasöründedir.

- `fps/project.godot`: Godot proje ayarları
- `fps/main.tscn`: Ana sahne
- `fps/main.gd`: Temel sahne, giriş ve ağ altyapısı
- `fps/art.gd`, `fps/map.gd`, `fps/v2.gd`, `fps/fix.gd`, `fps/v3.gd`: Sahne ve arayüz katmanları
- `fps/build.sh`: Android APK derleme betiği
- `.github/workflows/fps.yml`: GitHub Actions APK iş akışı

## Gereksinimler

- Godot 4.5
- Godot 4.5 ile eşleşen Android export templates
- Bash, wget, unzip ve sha256sum
- Android export için CI imzalama anahtarı

WebRTC eklentisi derleme sırasında sabitlenmiş `1.2.2-stable` sürümünden indirilir ve SHA-256 özeti doğrulanır. Böylece upstream'de yeni bir sürüm yayımlanması mevcut derlemeyi habersizce değiştirmez.

## Android APK oluşturma

Repo kökünden:

```bash
bash fps/build.sh
```

Başarılı derleme sonunda APK şu konumda oluşur:

```
fps/build.apk
```

Betik; Godot sürümünü ve export template klasörünü kontrol eder, WebRTC eklentisini doğrular, GDExtension kaydını oluşturur ve APK'yı dışa aktarır. Godot gerekli kaynak import işlemini export sırasında gerçekleştirir; ayrı headless import adımı çalıştırılmaz. Herhangi bir adım başarısız olursa işlem hata koduyla durur. Eski bir APK'nın yeni derleme başarılıymış gibi yüklenmesini önlemek için export öncesinde önceki çıktı silinir.

## GitHub Actions

Android APK işi artık yalnızca GitHub Actions sekmesinden `Run workflow` ile elle başlatılır. `fps/` dosyalarına yapılan commitler otomatik derleme başlatmaz; böylece değişiklikleri biriktirip istediğin zaman tek test çalıştırabilirsin. Oluşan `polyfps-apk` artifact'i 7 gün saklanır. İş akışı Node.js 24 kullanan güncel `actions/checkout` ve `actions/upload-artifact` sürümlerini kullanır.

## Çok oyunculu bağlantı

Bağlantı, iki oyuncunun oyun içinden oluşturduğu metin kodlarını karşılıklı paylaşmasına dayanır. Kodlar sıkıştırılmış JSON taşır. Uygulama kodu boyutunu sınırlar, JSON yapısını doğrular ve geçersiz WebRTC açıklamalarını reddeder.

Mevcut yapılandırma STUN kullanır. Bazı ağ türlerinde STUN tek başına bağlantı kurmaya yetmeyebilir; bu durumlarda TURN sunucusu yapılandırması gerekir.

## Notlar

- APK, CI ortamındaki test imzalama anahtarıyla üretilir. Mağaza dağıtımı için kendi güvenli release anahtarın ve imzalama yapılandırman kullanılmalıdır.
- `build.apk`, derleme çıktısıdır; kaynak dosyası olarak repoya eklenmesi gerekmez.

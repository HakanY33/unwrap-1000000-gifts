# Unwrap 1,000,000 Gifts (Roblox / Luau)

**Unwrap 1,000,000 Gifts**, *Wrap 1,000,000 Gifts* oyununun doğrudan devamı olan, 1–4 kişilik co-op, tek haritalı ve sonu olan sıcak (cozy) bir gelişim ve otomasyon oyunudur. Amaç, Noel sabahı dev oturma odasındaki dev yılbaşı çam ağacının altına Santa'nın dev çuvalından dökülen **1.000.000 hediyeyi** açıp içinden çıkan 3D oyuncakları şömine önündeki dev Oyuncak Sandığına doldurmaktır. Normal oynanışla **2–5 saat**, P2Skip ürünleriyle **~1 saat** sürer.

## Bağlantılı Hikaye & Ölçek (Toy-Sized Magic)
- İlk oyunun sonunda Santa 1.000.000 hediyeyi çuvalına doldurup Kuzey Işıklarına uçmuştu.
- **Giriş Sinematiği (4 durak + Skip butonu):** Noel sabahı! Santa dev şömine bacasından inip 1.000.000 hediyeyi dev yılbaşı çam ağacının altına döker ve ekibimizi oyuncak boyutuna küçülten eğlenceli bir büyü yapar (*Toy Story* ölçeği!). Dev şömine, dev koltuk, dev çam ağacı ve yana yatmış dev kırmızı çuval üstümüzde devasa yükselir; Santa görevi verir ve oyun başlar.
- **Bitiş Sinematiği:** Sayaç `0` olunca dev çam ağacı altın yıldız ışığıyla parlar, şömine önündeki dev Oyuncak Sandığı oyuncaklar ve havai fişeklerle taşar (`CHRISTMAS MORNING COMPLETE!`), ardından ekip Lobiye döner.

## Harita: Dev Sıcacık Noel Oturma Odası (`880×880` Toy-Scale Interior)
- **Zemin & Atmosfer:** Sıcak bal rengi ahşap parke + ortada devasa krem/kırmızı örgü Noel halısı, sıcak şömine ışığı, duvarlarda ahşap lambri ve dışarıda karlı Kuzey Kutbu'nu gösteren dev buzlu pencere (1. oyuna görsel gönderme!).
- **Merkez (`0, 0, 0`):** Tavanı delen **Dev Işıklı Çam Ağacı** + yanında yana yatmış dev kırmızı **Santa Çuvalı** ve ağacın etrafına yığılmış **695 oyulabilir bloklu 1.000.000 paketlik Hediye Dağı** (`GiftPile`). Paketler açıldıkça uçuşan ambalaj kâğıtları/kurdeleler çıkar, yığın fiziksel olarak erir ve ağacın altı açılır.
- **Teslim Noktası (`X = +218`):** Dev yanan **Taş Şömine** (çoraplar, çıtırdayan ateş) ve önünde açılan oyuncakların atıldığı **Dev Oyuncak Sandığı (`ToyChest`)** — `%25 / %50 / %75 / %90` ilerledikçe sandığın içi ve üstü gerçek 3D oyuncaklarla dolar!
- **Geliştirme Noktası (`X = -218`):** Oyuncak boyutuna göre dev **El İşi Çalışma Masası (`UpgradeWorkbench`)** (dev makas, sıcak masa lambası, kurdele ruloları).
- **Otomasyon & Konveyör Alanı (`Z = -218`):** 4 oyuncu için 4 renkli ayrı sıra (**P1 Kırmızı, P2 Mavi, P3 Yeşil, P4 Mor**). 2. oyuna özel **gerçek hareketli ışıklı Konveyör Bantları (Conveyor Belts)** açılan oyuncakları ağaçtan direkt şömine sandığına taşır + oyuncak boyutlu **Yardımcı Elfler** + **Otomatik Kutu Açma Makineleri**.
- **Oda Duvarları:** Dev koltuk, kitaplık, süt & kurabiye sehpası ve yüksek görünmez duvar bariyerleriyle harita dışına çıkış tamamen engellidir + `Y < -25` güvenlik ağı.

## Ana Oynanış Döngüsü
1. **Paket Açma (Unwrap):** Oyuncular ağaç altındaki 1.000.000 paketlik yığından eldeki aletle hediyeleri yırtıp açar (uçuşan ambalaj kâğıtları + içinden çıkan 3D oyuncaklar!).
2. **Taşıma & Teslimat:** Açılan 3D oyuncaklar karakterin sırtında/kucağında (en fazla 10 görsel oyuncak) taşınır ve şömine önündeki **Dev Oyuncak Sandığına (`ToyChest`)** bırakılarak Cash kazanılır (teslimatta kavisli uçuş efekti).
3. **Nadirlik:** Normal (`1x`), Rare Altın Oyuncak (`3x`) ve Legendary Kozmik/Kristal Oyuncak (`10x`). Ayrı envanter veya takas yoktur.

## 7 Paket Açma Aleti (Sıralı İlerleme)
1. **Bare Hands** (Elle Yırtma) — Ücretsiz
2. **Safety Scissors** (Küçük Makas)
3. **Ribbon Cutter** (Kurdele Kesici)
4. **Box Opener** (Hızlı Kutu Açıcı)
5. **Air Shredder** (Havalı Kâğıt Parçalayıcı — ışın/hava akımı)
6. **Magic Unwrap Wand** (Sihirli Açma Asası — parçacıklı ışın)
7. **Starlight Mega Beam** (Yıldız Işını — çift namlulu dönen yıldızlı üst seviye alet)

## 9 Yükseltme (2–5 Saat Ekonomi — Rebirth/Pet/Takas Yok)
- **Kişisel (5):** `CarryCapacity`, `ToyValue`, `UnwrapSpeed`, `WalkSpeed`, `ToyLuck`
- **Otomasyon (4 — Her Oyuncuya Ayrı Renkli Sıra!):**
  - `HelperElves` (Max 14 — renkli oyuncak boyutlu elfler)
  - `ElfPower` (Max 14)
  - `ConveyorUnwrappers` (Max 8 — gerçek konveyör bantlı kutu açma makineleri!)
  - `MachinePower` (Max 8)

## Etkinlikler & Cilalama (İlk Günden v1.4 Kalitesi!)
- **Christmas Morning Magic Event (Golden Snowfall muadili):** Şömine altın parıltısı, sıcak altın kıvılcımlar, özel neşeli müzik crossfade'i, oyuncu altın aurası (`2x Cash & 2x Luck`).
- **Mystery Golden Present:** Her 4 dk'da bir erişilebilir alanda çıkar, `AlwaysOnTop` mesafe/süre göstergeli dev altın ışık sütunu, açınca konfeti + Team Jackpot + Mega Hız.
- **Milestone Havai Fişekleri:** `250K / 500K / 750K / 900K` dönüm noktalarında odada kutlama konfeti/havai fişekleri.

## Kritik Teknik Kurallar (Tekrar Hata Yapma!)
- Detaylı mühendislik rehberi için [ROBLOX_COOP_PLAYBOOK.md](ROBLOX_COOP_PLAYBOOK.md) dosyasını oku.
- **Tek-Place Çoklu Özel Sunucu:** `SERVER_ROLE = "LOBBY" | "GAME" | "HYBRID"` (`ReserveServer` + `TeleportAsync`).
- **Yüzen Lobi Adası:** `(0, 500, 6000)` koordinatında ayrı **Cozy Şömine Rafı / Çatı Katı Lobisi** (1–4P çardaklar, 3 Kişisel Save Slotu, Canlı `REJOIN RUN`, `JOIN FRIEND`, `SocialService` Oyun İçi Davet, Top 20 Bağış, `+2` Bildirim Ödülü).
- **Ses Sistemi:** Tüm `AudioPlayer` ve `AudioDeviceOutput` mutlaka `SoundService` altında (`Esc + R` resetinde kesilmez!); akıllı SFX cooldown + `CALM SFX` modu.
- **Görsel & Animasyon:** `TextLabel` için `ApplyStrokeMode.Contextual`, `AnimationConstraint` uyumlu `.Transform` (`RunService.Stepped`), Bloom patlatmayan `Beam`/hafif ışık, `StreamingEnabled` güvenli `ModelStreamingMode.Persistent` ve sıfır top-level `Workspace:WaitForChild` (client).
- Tüm oyun içi UI/tabelalar **İngilizce** (Creator Dashboard'dan Roblox ATC + Automatic Translation açılır).
- Sadece o an istenen işi yap, gereksiz uzun açıklamalar ekleme.

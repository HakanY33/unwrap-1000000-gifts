---
tags: [roblox, luau, gamedev, coop-incremental, playbook]
updated: 2026-12-19
source_project: Wrap 1,000,000 Gifts (v1.4 Live)
---

# Roblox 1,000,000 Co-op Incremental Playbook

*Wrap 1,000,000 Gifts* (v1.0 → v1.4) canlı üretim ve çok oyunculu testlerinden çıkarılan, her yeni 1–4 kişilik co-op sonlu artımlı/otomasyon oyununda ilk günden kullanılacak kanıtlanmış mimari ve tuzak listesi.

## 1. Tek-Place Çoklu Özel Sunucu Mimarisi
Ayrı sub-place açmaya gerek kalmadan tek Place ID ile sınırsız 1–4 kişilik izole oda:
- `IS_RESERVED_GAME_SERVER = (game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0)`
- `SERVER_ROLE`: Studio'da `"HYBRID"`, canlıda Reserved Server ise `"GAME"`, herkese açık sunucuda `"LOBBY"`.
- Lobideki 1–4P çardaklar dolunca / sayaç bitince / Host `START NOW` basınca `TeleportService:ReserveServer(GAME_PLACE_ID)` + `TeleportAsync` ile sadece o ekibe özel yeni `1,000,000` sunucusu açılır.
- **Lobi İzolasyonu:** Lobi `(0, 500, 6000)` koordinatında (oyun haritasından 6.000 stud uzakta). `InLobby` attribute'u client UI'ı, araçları, sesleri ve etkinlikleri tamamen ayırır.

## 2. 3 Kişisel Save Slotu (`DataStore`)
- DataStore adı oyun başına benzersiz (örn. `Unwrap1M_Saves_v1`), key mutlaka `tostring(player.UserId)` (RTBF uyumlu).
- Her slotta (`"1"`, `"2"`, `"3"`): `GiftsLeft`, `ElapsedSeconds`, `Cash`, `ToolTier`, `OwnedTools` (string key!), `Levels`, `WrappedTotal`, `NextMilestoneIndex`, `PartyLabel`, `Completed`, `UpdatedAt`.
- **Kayıt Tetikleyicileri:** Her 45 saniyede oto-kayıt + `LOBBY` butonunda + `PlayerRemoving` + `game:BindToClose` + `SETTINGS → SAVE NOW`.
- **Yükleme:** Host'un seçtiği slot merkez yığını (`restoreMountainToGiftsLeft`) orantılı oyar ve `nextMilestoneIndex`'i `WrappedTarget` üzerinden ileri sarar; her oyuncu kendi seçtiği slottan kendi Cash/Tool/Upgrade/Otomasyonunu yükler. `CharacterAdded` içinde intro sinematiği oynatmadan önce `session.SaveLoaded` beklenir (kayıtlı oyunda intro atlanır).

## 3. Canlı Geri Katılma (`REJOIN`), Arkadaşlar & Davet
- **MemoryStore (`GetHashMap`):** Aktif Reserved Game Server her 25 saniyede bir tüm `runParticipants` için `u_<userId>` kaydını günceller (`AccessCode`, `HostName`, `GiftsLeft`, `PlayersCount`, `UpdatedAt`, TTL `1800s`, stale sınırı `120s`). Bitişte ve `BindToClose`'da temizlenir.
- **RAM Snapshot (`savedRunProgress[userId]`):** Oyundan düşen/çıkan oyuncunun o anki tüm ilerlemesi sunucu RAM'inde saklanır; aynı odaya `REJOIN RUN` ile dönünce her şey (elf/makine dahil) anında geri gelir.
- **Güvenlik:** Client'tan gelen `AccessCode` asla körü körüne kabul edilmez — sadece sunucunun `MemoryStore`'dan doğrulayıp `allowedRejoinCodes[player]` tablosuna yazdığı kodlara ışınlanır.
- **Oyun İçi Davet:** `SocialService:CanSendGameInviteAsync` + `ExperienceInviteOptions` (`LaunchData = "invite_" .. localPlayer.UserId`). Davetle lobiye giren oyuncuda en üstte altın çerçeveli `INVITE FROM` + `JOIN` kartı çıkar.

## 4. 4 Oyuncu Renkli Otomasyon Sıraları & Performans
- Her oyuncu kişisel otomasyonuna sahiptir (save slotları ve takım liderlik tablosuyla tam uyumlu).
- Sunucu her oyuncuya `1..4` arası boş bir **Bay** atar (Kırmızı / Mavi / Yeşil / Mor) ve `PlayerRemoving`'de serbest bırakır.
- Makineler asla aynı `Z` satırına üst üste konmaz; her oyuncunun kendi `Z` sırası vardır (4 × 8 = 32 makine sıfır çakışma).
- **Tek Animasyon Döngüsü:** 32 makine için 32 ayrı `while` döngüsü açmak yerine tek bir paylaşılan `animatedMachines` döngüsü (`0.05s`) çalıştırılır. Fırlatmalar bay/slot bazlı kademeli gecikmeyle dağılır.

## 5. Ses Motoru (`SoundService` + Anti-Fatigue)
- **Kritik Kural:** `GameAudio` klasörü kesinlikle `PlayerGui` değil **`SoundService`** altında oluşturulur — yoksa `Esc + R` karakter sıfırlamada tüm sesler kalıcı olarak kesilir!
- **Geç Oyun Kulak Koruması:** Hızlı aksiyon seslerine per-SFX cooldown (`0.15s`–`0.22s`), Legendary efektine loud sting yerine yumuşak zil (`0.65s` cooldown), seri aksiyonda pentatonik pitch + `%32` ses yumuşatma ve `SETTINGS` içinde tek tıkla **`CALM SFX: ON/OFF`**.
- **Etkinlik Müzik Crossfade:** Özel etkinlikte (Golden Snowfall / Christmas Morning Magic) iki `AudioPlayer` arasında `TweenService` ile `1.2s` yumuşak ses geçişi.

## 6. Ekonomi & Monetizasyon Kuralları
- **2–5 Saat Hedefi:** 1P Free ~3.5–4s, 2P Free ~2.5s, 4P Free ~2s, 1P P2Skip ~1s. Python simülatörüyle kanıtla; araç atlama (tool-skip) tuzağı ve monotonluk hatası olmasın.
- **Impulse Robux Fiyatlandırması (P2W Yok — Sadece Zaman Kazandırır):**
  - GamePass'ler: `199 R$` (Auto-Deliver), `129 R$` (2x Speed), `99 R$` (Golden Super Helper), `79 R$` (2x Rare Luck).
  - DevProduct'lar: `3 R$` (15m 2x), `5 R$` (5m Server Event), `9 R$` (10m Server Event), `15 R$` (+5K Express Burst).
  - Top 20 Bağış Panosu: `5 / 15 / 50 / 100 / 500 R$` (`OrderedDataStore`).
  - Settings → Promo Kodlar (`DataStore` tek kullanımlık) + `ExperienceNotificationService:PromptOptIn()` ile `+2` kalıcı kapasite.

## 7. Sert Çarpılan Tuzaklar (Bir Daha Asla Yaşama!)
1. **Bloom Whiteout:** Dev `Enum.Material.Neon` gökyüzü parçaları `BloomEffect`'i bembeyaz patlatır → Gökyüzü efektlerinde her zaman **`Beam`** (`LightEmission <= 0.6`) kullan.
2. **R15 `AnimationConstraint`:** Modern R15 karakterlerde `joint.C0` salt-okunurdur (`Property is read only`) → Eklem animasyonlarını `RunService.Stepped` içinde `pcall` ile `joint.Transform` üzerinden uygula.
3. **Siyah Yazı Kutuları:** `UIStroke` `TextLabel` üzerine uygulanırken `ApplyStrokeMode.Contextual` kullan (`Border` kutu çizer!).
4. **Shop Dead-Click:** Cash değiştikçe tüm Shop UI'ı yıkıp yeniden kurma — `updateShopAffordabilityInPlace` ile sadece buton rengini güncelle.
5. **StreamingEnabled:** Client'ta top-level `Workspace:WaitForChild` kullanma; ana yapılar `ModelStreamingMode.Persistent` olsun; sinematik öncesi `RequestStreamAroundAsync`.
6. **Harita Dışına Çıkış:** Çevreye yüksek görünmez bariyer duvarları + sunucuda `Y < -25` güvenlik ağı koy.
7. **Mystery Box Görünürlüğü:** Erişilebilir ön/yan alanda spawn et, `AlwaysOnTop = true` canlı mesafe/süre billboard'u + dev ışık sütunu + `75s` ömür ver.
8. **Otomatik Çeviri (ATC):** Tüm oyun içi metinler İngilizce yazılır; yayınladıktan sonra Creator Dashboard → Localization → **Automatic Text Capture (ATC)** + **Automatic Translation** açılır.

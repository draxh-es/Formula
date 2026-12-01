# F1 AutoRace PC — Proje Rehberi

3D F1 arcade-roguelite yarış oyunu. **Godot 4.7.2, GDScript 2.0**, Windows PC hedefli.
15 numaralı aşamada ("Aşama N") geliştiriliyor; her aşama kullanıcının yapıştırdığı bir spec'tir.

## Durum (son güncelleme: 2026-11-25)
- **Aşama 1–15 tamamlandı ve test edildi (v1.0.0):** menü, 25 pist, sürüş, yarış, 16 yetenek kartı,
  6 parça + merge, 22 pilot (Max Verstappen #1), mağaza/sandık, VIP, F12 Geliştirici Paneli,
  görevler, 30 aşamalı kariyer + 7 lig, GP lastik/pit stop (Aşama 12), kazalar/bayraklar/Güvenlik Aracı/
  kırmızı bayrak, 25 yarışlık GP sezonu ve yarış ortası kaydet-devam et (Aşama 13), prosedürel ses
  (AudioManager) + kokpit vites/LED, yakınlık radarı, gelişmiş mini harita (Aşama 14), JSON kayıt (oto-kayıt,
  yedekten kurtarma, pano yedeği), ekran/grafik ayarları, Oyundan Çık (Aşama 15).
- **Görsel paket (2026-11-26):** detaylı prosedürel F1 aracı (`f1_car_visual.gd`: hiyerarşik kökler, DRS, fren ısısı,
  kıvılcım, hasar, parça seviyesine göre aero detayları) + garajda ışık altında süzülen gerçekçi 3D parça görselleri
  (`part_hologram.gd`, `REALISTIC_STYLE`), üst ortada arka ayna (Ayarlar/Ekran: "Arka Ayna"), alt ortada ilk (v1.0.0)
  tasarım görünümünde tek panel gösterge (RaceHUD `_build_cockpit`: vites | 15 LED | hız, renkli hız çubuğu, Overtake/DRS
  çubuğu, durum rozetleri; 112 px, tuş ipucu satırının üstünde; eski CarTelemetryPanel yarışta gizli), aktif yetenekler mini haritanın altında;
  araç GP kutusu / yetenek panelinin arkasına girince panel saydamlaşır.
- Kalan: `.exe` export — Godot 4.7.2 export şablonları kurulu değil (Editor → Manage Export Templates →
  Download and Install), sonra Project → Export → Windows Desktop → `build/F1AutoRacePC.exe` (`export_presets.cfg` hazır).
- **Git deposu** (`main` dalı, 2026-11-25'te Aşama 1–11 ile başlatıldı). Her aşama bitince test edilip
  tek commit olarak kaydedilir; mesaj biçimi: `Aşama N: <kısa özet>`. Uzak depo (GitHub) henüz yok.
  `.godot/`, `build/`, `_tmp_test/` takip edilmez; `.gd.uid` dosyaları takip edilir.
- Git öncesi eski elle yedekler: `Documents\F1AutoRacePC_backup_asama4…11` (artık gerek yok, silinebilir).

## Kesin kurallar (her aşamada geçerli)
- Tüm oyun içi metinler **Türkçe** (Türkçe büyük harf için `i→İ`, `ı→I` dönüşümü yapan yardımcıları kullan).
- Harici 3D model / doku / ses dosyası **yok**; her şey kodla üretilir. `.tscn` dosyalarına rastgele `uid://` yazma.
- Tipli GDScript (tipli değişkenler, `Array[T]`). Tüm UI düğümleri kodla kurulur.
- **Gerçekçi F1 değerleri:** her şey birleşse de (parçalar + pilot + VIP + kartlar + DRS) azami hız **362 km/s**,
  dinamik hız çarpanı en fazla **1.16x**. AI'da rubber-banding yok.
- **Saf şans:** kutularda/sandıklarda garanti / pity sayacı **asla** yok. VIP şansı yalnızca Epik+ oranına **nispi**
  çarpan (VIP 1/2/3: ×1.10/×1.20/×1.35); fark en düşük nadirlikten düşülür, toplam %100.
- Kamera geçişi yok (sabit araç arkası), manuel boost tuşu yok; sürüş A/D veya ←/→ ile serbest yatay.
  Gaz ve fren **otomatik**; virajda asla manuel fren yok. Tek manuel girdi "Yavaşla" (S / ↓, `slow_down`):
  yalnızca düzlükte (birinin arkasına geçmek için), virajda yok sayılır.
- 5 turluk Normal/Kariyer/Lig yarışları 8 araç ve rastgele pistte (üst üste aynı pist yok).
  Lastik/pit/bayrak/sezon **yalnızca** Gerçek GP modunda (40–60 tur, 22 araç).

## Mimari
- Autoload'lar (`project.godot` sırası): `GameConstants`, `EventBus`, `TrackDatabase`, `AudioManager`, `GameState`, `DevConsole`.
- Tüm oyuncu verisi `GameState`'te; değişiklikler yalnızca onun metotlarıyla yapılır ve `EventBus` sinyallerini yayar.
  Kalıcı veriler saf `Dictionary`/`Array`; `SaveManager` (scripts/core) JSON yazar, yüklemede `sanitize_*` + `restore_numbers`
  tam sayıları ve int anahtarları geri kurar. Yeni kalıcı alan eklersen `export_save_dictionary` / `apply_save_dictionary`a da ekle.
- Klasörler: `scripts/autoload`, `core`, `car`, `race`, `track`, `cards`, `garage`, `drivers`, `economy`, `missions`,
  `progression`, `gp`, `ui`.
- Parça anahtarı `part_type` (eski `type` hâlâ okunur). Pilot kimlikleri `max_verstappen` biçiminde.
  AI araçları nötr (1.0) parça statlarıyla; lig/kariyer temposu `RaceGridData.build_grid(..., grid_options)` ile.
- Ana menü ekranları (`garage`, `drivers`, `shop`, `missions`, `race_modes`, `leagues`, `vip`, `settings`)
  **kendi kendini yeniler**; `main_menu.gd` bunları `state_changed`'de yeniden kurmaz (`SELF_REFRESHING_SCREENS`).
- Büyük yarış dosyaları (`race_manager.gd`, `f1_car.gd`) çalışıyor; gereksiz yere baştan yazma, hedefli düzenle.
- **Dönüş fiziği (turn-physics dalı):** pist üstü hız + yatay hareket `scripts/car/car_physics.gd` (`CarPhysics`, tüm
  katsayılar `@export`, ayar dosyası `resources/car_physics_default.tres`); kontrol katmanı `car_controls.gd`
  (throttle/brake/steer). Viraj limiti v = sqrt(mu_etkin·g·R); R = kalibre merkez eğriliği + üç noktadan çember farkı
  (ofset + yatay hareket) → dış-iç-dış çizgi hızlı. Limit aşılırsa understeer (dışa kayma). Yüzey: |lat| ≤ 1 asfalt,
  kerb bandı (pist verisi `kerb_width`, `kerbs_on_straights`), ötesi çim; bariyerde durur. `lateral_pos` artık ±1'i
  aşabilir (sınır `TrackSpline.get_track_limit_lateral`). Araç fiziği **yalnızca `_physics_process`'te** (sabit 60 Hz,
  deterministik); görsel `F1Car.update_visual` ile `_process`'te interpolasyonlu, kamera `visual_distance/visual_lateral` okur.
  Sinyaller: `surface_changed`, `kerb_rumble`, `track_limits_exceeded` (+ `track_limit_events` kaydı).
- **AI (ai-surus dalı):** yarış çizgisi `scripts/track/racing_line.gd` (`RacingLine.get_for(spline)`, pist başına bir kez,
  ağırlıklı en az eğrilik + yatay hareket cezası). AI direksiyonu hedef yatay hız komutu (tam kırma yok); otomatik pilot
  AI'da tahmini kendi planına (`F1AIDriver.get_planned_lat`) dayandırır. **Sürüş becerisi** `driving_skill` 0..1
  (Çaylak/Amatör/Kulüp/Profesyonel/Elit): viraj limit payı 0.90→0.97 ve çizgi kullanımı %55→%100. Kariyer aşama 1→30 =
  0→1, lig Bronz→Şampiyon = 0→1, Gerçek GP lige göre; boss +0.10; grid girdisinde `ai_skill`. Tempo (skill_pace)
  aralıkları ayrıca aynen geçerli. Pist kalibrasyonu (`_simulate_lap`) da sürtünme çemberli fren kullanır.
- **Yatay sürtünme (yatay-scrub dalı):** gerçek yatay hız (lat − önceki_lat)·yarı_genişlik/dt (understeer kayması hariç,
  1 tick gecikmeli) → sürtünme ivmesi k·v² (k_düzlük 0.04 → k_viraj 0.07, pist merkez yarıçapı 1000→250 m) +
  geçici tavan hedef·(1 − c·(|v|−1 m/sn)); hız tavanın üstündeyse gaz kesilir, fren YAPILMAZ. Alanlar `F1Car.scrub_*`,
  katsayılar CarPhysics "Yatay Sürtünme" grubu. Debug göstergesi `ScrubDebugOverlay` (`debug_scrub_overlay` ile kapatılır).
- **Otomatik yarış çizgisi (developer, 2026-11-27):** yarışta **L** (`auto_racing_line` girdisi) aç/kapa; ayar
  `display_settings.auto_racing_line` (varsayılan kapalı, kayda yazılır, `GameState.set_auto_racing_line`). Açıkken A/D basılı
  değilse oyuncu direksiyonunu `F1Car._line_driver` (Elit beceri, `F1AIDriver.follow_line_only` = sollama/savunma yok,
  yan yana güvenlik var) verir; A/D'ye basınca anında oyuncu. Otomatik pilot tahmini `F1Car.get_steering_plan()` ile bu
  planı kullanır. HUD: sağ altta "OTO ÇİZGİ: AÇIK/KAPALI [L]". Tempo/statlara etkisi yok; önündeki araca takılır (sollamaz).
- **Savrulma planı (kullanıcı onayı 2026-11-28):** Adım 1 = görsel gövde duruşu + dinamik kamera (YAPILDI); Adım 2 = oversteer
  fiziği, risk/ödül dengesi: oto çizgi limitin ~%94'ünde ve neredeyse hiç savrulmaz, manuel sürüş %97'ye kadar ama limitte sert
  direksiyon / arka tekerle kerb-çim / temas / aşınmış lastikte savrulur; otomatik karşı direksiyon, nadir tam spin (birkaç sn
  kayıp, yarış devam); Ayarlar'da "Savrulma: Kapalı / Hafif / Gerçekçi"; klavye direksiyonu kademeli; AI beceriye göre.
- **Gövde duruşu (Adım 1, yalnız görsel):** `F1Car._update_body_attitude` (her karede) → `visual.rotation.y` =
  viraj kayma açısı (yanal ivme/40 m/sn² × 0.08 rad, burun içe) + understeer (burun içe, ≤0.10 rad) + kerb/çim yalpalaması,
  en fazla 0.16 rad. `visual_attitude_yaw` / `visual_lateral_g` alanlarını `ChaseCamera` okur: virajda 0.5 m dışa kayar,
  bakış 0.6 m içe, gövde açısının %35'ini izler, ~0.9° yatar (SWING_* sabitleri). Fizik / tur süreleri değişmez.
- **Savrulma fiziği (Adım 2, YAPILDI):** `scripts/car/car_oversteer.gd` (`CarOversteer`, araç başına `F1Car.oversteer`,
  RNG kimlikten deterministik). Durum: `slip` (gövde açısı, rad, + = burun sola) + `slip_rate`; otomatik karşı direksiyon
  = sönümlü yay (RECOVERY_K / ZETA), açı SPIN_THRESHOLD'u aşarsa tam spin (360°, SPIN_DECEL, dışa kayma, direksiyon/gaz yok,
  sonra devam). Tetikleyiciler: oyuncu limitte (tutuş kullanımı > 0.90) sert direksiyon (yol eğriliği sarsıntısı > 55 m/sn³),
  çim/kerb, temas başlangıcı, AI hatası (kullanım > 0.72, Çaylak 0.03/sn → Elit 0.004/sn, %15 büyük hata), GP lastik < %40.
  Mod `display_settings.spin_mode` (0 Kapalı, 1 Hafif varsayılan, 2 Gerçekçi; Ayarlar → Ekran "Savrulma"), RaceManager
  `CarOversteer.mode`'a yazar (tüm araçlar). Oto çizgi: limit payı `F1Car.AUTO_LINE_MARGIN` 0.94 + itki ×0.2.
  Klavye direksiyonu kademeli (`KEYBOARD_STEER_RATE`). Görsel: `visual.rotation.y = attitude + visual_slip` (tick arası
  interpolasyon, 2π sarma düzeltmeli); kamera savrulmanın en fazla 0.3 rad'ını izler; oyuncu spininde "SPİN!" mesajı.
  Test (3 tur × Monza/Silverstone/Monaco): oto çizgi 0 savrulma; klavye botu Hafif 9 turda 2 savrulma 0 spin, Gerçekçi
  ~4–18 savrulma/tur, 9 turda 1 spin; AI Gerçekçi'de Çaylak ~1 savrulma / 5 araç-tur, Hafif'te yalnız küçük yalpalama.

## Test yöntemi
- Derleme kontrolü:
  `Godot_v4.7.2-stable_win64_console.exe --headless --path <proje> --editor --quit` → çıktıda `SCRIPT ERROR` / `Parse Error` olmamalı.
- Mantık/yarış testi: proje içinde geçici `_tmp_test/` sahnesi yaz, `--headless --fixed-fps 30 res://_tmp_test/x.tscn` ile çalıştır,
  bitince klasörü sil.
- Arayüz kontrolü: `--headless` olmadan çalıştırıp `get_viewport().get_texture().get_image().save_png(...)` ile
  ekran görüntüsü al ve incele.
- Testlerde İLK satır `GameState.autosave_enabled = false` olmalı: kayıt `user://f1_autorace_save.json`
  (`%APPDATA%Godotpp_userdataF1 AutoRace PC`) gerçek oyuncu kaydıdır, test onu ezmemeli. Sonra `reset_to_defaults(false)`.
- Yarış testlerinde test düğümüne `process_mode = PROCESS_MODE_ALWAYS` ver: kart seçimi / kırmızı bayrak ağacı duraklatır,
  aksi halde test takılır. `Engine.time_scale = 1.5` + `--fixed-fps 30` ile 22 araçlı GP ~300 FPS çalışır.
- HUD öğelerini her karede yeniden stillendirme (StyleBox kurmak çok pahalı) — yalnızca durum değişince güncelle.
- **Yarış testlerinde `race_scene` örneğine add_child'dan ÖNCE `skip_intro = true` ver** (oyun arayüzünden beri GP dışı
  yarışlar BAŞLA tanıtım kartında bekler). Arayüz: `GameTheme` (yazı tipi/buton stili), autoload `UiFx` (buton animasyon/ses,
  `count_up`, `enter`), `CarShowcase` (3D vitrin), `IconGlyph` (çizim ikon), `ProgressGuide` (Sıradaki Hedef).

## Yanıt biçimi (kullanıcının tercihi)
- Spec'ler "tam dosyayı ver" der; dosyalar doğrudan projeye tam halleriyle yazılır, sohbete yapıştırılmaz —
  istenirse belirli bir dosya gösterilir.
- Yanıtın sonunda: test sonuçları, spec'ten sapmalar, güncel klasör ağacı ve
  "Aşama N tamamlandı, Aşama N+1 için hazırım".

## Görsel paket 3 — araç tasarımları (arac-tasarimlari dalı, 2026-11-27)
- `scripts/car/car_design_database.gd` (CarDesignDatabase): 8 tasarım ekseni (ön kanat 5, burun 4, sidepod 4, arka kanat 4,
  motor kapağı 3, jant 4, Halo 3, desen 15) + 12 hazır tasarım; oyuncu tasarımı `GameState.car_design`
  ({design, primary/secondary/accent/helmet "#rrggbb", preset}) kayda yazılır; `set_car_design()` ile değişir.
- `F1CarVisual.set_design()` tasarıma bağlı mesh'leri "taban@etiket" anahtarlı paylaşımlı mesh'lerle değiştirir
  (ör. `chassis_primary@n1s2e0`), `set_design_colors()` + `mat_accent` desen rengi. Geometri: dosya sonundaki
  "TASARIM GEOMETRİLERİ" bölümü (NOSE_T / MONO_T / POD_P parametreleri; desenler bu yüzeylere oturur).
- Tasarım Stüdyosu: `scripts/ui/car_design_panel.gd` (ana menüde "Tasarım Stüdyosu", kendi 3B dünyasında dönen önizleme).
- Yarış: oyuncu aracı tasarımı kullanır (pilot renkleri açıksa yalnız renkler pilottan); AI takımları
  `CarDesignDatabase.ai_design_for(takım)` ile sabit, çeşitli tasarımlar alır. Tamamen görsel; statlara etkisi yok.

## Hız hissi + motor sesi (ses-efekt dalı, 2026-11-27)
- Fizikten AYRI düğümler, yalnızca okur (`current_speed`, `get_reference_top_speed_kmh()`, `surface`, `controls.manual_slow`):
  `scripts/fx/speed_fx.gd` (SpeedFX: FOV 58→72 dikey, %70 hızdan sonra kenar shader'ı — çizgi/bulanıklık, kerb/çim/asfalt
  kamera titreşimi; ChaseCamera.speed_fx üzerinden), `scripts/audio/engine_audio.gd` (EngineAudio: oyuncu motoru, rüzgar,
  kerb/çim, fren, konumsal rakip motorları), `scripts/track/trackside_markers.gd` (direk/tabela/fren mesafe tabelaları).
- Ortak sentez: `scripts/audio/engine_synth.gd` (EngineSynth: PolyBLEP bant sınırlı dalga, sanal 8 vites = azami hıza göre,
  yumuşak tavan CEILING_HZ 585), `scripts/audio/sfx_synth.gd` (SfxSynth: katmanlı çarpışma sesleri 3 stil × 3 güç × 3 çeşit + döngüler).
  AudioManager yarışta `set_external_engine(true)` ile susar; start/stop/pause durumu yine AudioManager'da.
- Ayar bayrakları: `display_settings.effects` (Hız & Ses Efektleri), `display_settings.speed_fx_style` (0–3),
  `audio_settings.crash_style` (0 Gerçekçi, 1 Tok, 2 Hafif). Bayrak kapalı: SpeedFX/direkler kurulmaz, kamera eski FOV'da,
  yalnızca oyuncu motoru çalar.
- HUD vites göstergesi motor sesiyle aynı modeli kullanır (`RaceHUD.compute_gear_rpm(hız, azami_hız)`); 8. viteste LED yanıp sönmez.

## OYUN ARAYÜZÜ — DEVAM NOTU (oyun-arayuzu dalı, 2026-11-28)
Kullanıcı isteği: "arayüz oyun gibi hissettirmiyor" → A–F'nin hepsini **`oyun-arayuzu`** dalında yap
(worktree `Documents\F1AutoRacePC_ui`, `developer` b6c73af'tan), test et, bitince **`developer`'a birleştir**
(`Documents\F1AutoRacePC_dev` klasöründe `git merge oyun-arayuzu`). Kullanıcı uyuyor; onay beklemeden bitir.
Her faz ayrı commit. Her fazda pencereli ekran görüntüsüyle kontrol et (yol `C:/...` biçiminde olmalı).

**Plan ve durum:**
- [x] **B — görsel dil (BİTTİ):** tema yazı tipi tür bazında (`theme.default_font` pencere temasında yetmiyor).
  - [x] `scripts/ui/game_theme.gd` (GameTheme): SystemFont Bahnschrift (kalın/başlık = FontVariation wght/wdth),
        `apply_button_style(button, Kind.PRIMARY/SECONDARY/GHOST/GOLD)` eğik (StyleBoxFlat.skew) F1 butonları,
        kök tema (kaydırma çubuğu, PopupMenu, ipucu, CheckBox, LineEdit).
  - [x] `scripts/autoload/ui_fx.gd` (autoload **UiFx**, project.godot'a eklendi): kök temayı uygular, `node_added` ile
        HER butona hover büyüme + ses, basma/yaylanma, PRIMARY/GOLD'da onay sesi; yardımcılar `enter`,
        `enter_staggered`, `count_up(label, from, to, …)`, `pulse`.
  - [x] AudioManager: `play_ui_hover/confirm/swipe/tick/reward` (+ ayrı `_ui_hover_player`).
  - [x] UiKit: `make_label` bold → GameTheme kalın/başlık yazı tipi (22pt+ başlık), `make_button` → `apply_button_style`
        (accent=PRIMARY; tıklama sesi artık UiFx'te), yeni `UiKit.make_gold_button`. Derleme temiz (commit edildi).
        NOT: `name_to_tag` statik değil → `TextServerManager.get_primary_interface().name_to_tag(...)`.
  - [ ] Henüz EKRAN GÖRÜNTÜSÜYLE KONTROL EDİLMEDİ (yazı tipi / eğik butonlar / hover). Sıradaki iş: pencereli
        çalıştırıp ana menü + garaj + mağaza görüntüsü al, sorun varsa düzelt; sonra C (main_menu yeniden yazımı).
  - [ ] C için hazırlık: tekrar kullanılabilir `CarShowcase` (scripts/ui/car_showcase.gd) — CarDesignPanel
        `_build_preview_column` (SubViewport, own_world_3d, ışıklar, disk + kırmızı halka, F1CarVisual, kamera
        (4.3, 2.1, 5.0) fov 34) örnek alınacak; tasarım: `set_design(GameState.car_design.design)` +
        `set_design_colors(CarDesignDatabase.get_color(d, primary/secondary/accent/helmet))` +
        `apply_part_visual_tiers(GameState.equipped_parts)`. Kariyer bilgisi: `CareerDatabase.get_stage(n)` →
        title, chapter_name, is_boss, recommended_pr, pass_position, first_clear_rewards{coins,diamonds,crates}.
  - DURUM: kullanıcı "wait" dedi (2026-11-28) → B'nin UiKit adımı bitirilip durduruldu; devam için kullanıcı onayı bekle.
- [x] **A — temizlik (BİTTİ)** (main_menu yeniden yazılırken): "Aşama N Test", "Grid Testi", "PİST VERİTABANI … HAZIR",
      "AKTİF (AŞAMA N)", "F12: Geliştirici Paneli", Kontroller listesindeki F12 satırı kaldırılacak; Sürüş Testi →
      **"Serbest Antrenman"**, Pist önizleme → **"Pist Rehberi"** (Yarış Modları'nda ikincil buton olarak kalsın).
      `driver_database.gd:75` "(Aşama 12 GP stratejisinde…)" → "(GP lastik stratejisinde…)";
      `test_drive_scene.gd:211` "F1 SÜRÜŞ TESTİ • AŞAMA 3" → "SERBEST ANTRENMAN". Teknik metinler sadeleşecek
      (ör. race_modes "AI seviyesi: tempo 0.958–0.982" → "Rakipler: Çaylak").
- [x] **C — yeni ana ekran / gezinme (BİTTİ; `CarShowcase`, `IconGlyph`, yeni main_menu.gd):** sol "NAVİGASYON" paneli kalkar → üst barın altında yatay sekme çubuğu
      (aktif sekme kırmızı alt çizgi; rozet sayaçları korunur: Mağaza ücretsiz kutu, Görevler, Ligler).
      Ana ekran: solda 3D dönen oyuncu aracı (CarDesignPanel'deki önizleme dünyasına bak), sağda büyük
      **"DEVAM ET — Kariyer Aşama N: ad"** kartı (ödül önizlemesi + Önerilen/Senin PR), altında Hızlı Lig / Gerçek GP;
      altta ikonlu kutucuklar (Garaj, Pilotlar, Mağaza, Görevler, Ligler, Tasarım) — ikonlar `_draw` ile çizilir.
      Para/elmas üst barda `UiFx.count_up` ile sayarak değişir; ekran değişiminde `UiFx.enter` + `play_ui_swipe`.
      "Oyundan Çık" ayarlar/ana ekran altında küçük.
- [x] **D — ilerleme rehberi (BİTTİ; `ProgressGuide`, `ProgressIntroOverlay`, `GameState.progress_intro_seen`):** `scripts/progression/progress_guide.gd` (ProgressGuide.get_next_goal() →
      {title, detail, button, screen/action}); öncelik: ücretsiz kutu → alınabilir görev → birleştirilebilir parça →
      PR önerilenin altında → kariyer yarışı. Üst barın altında "SIRADAKİ HEDEF" şeridi. İlk açılış 4 adımlık tanıtım
      (Yarış → Para/kutu → Parça birleştir → PR artar → Sonraki aşama); `GameState.tutorial_seen` kayda yazılır
      (export/apply_save_dictionary!), Ayarlar'da "Nasıl Oynanır" ile tekrar açılır.
- [x] **E — yarış öncesi / sonrası (BİTTİ; `RaceIntroOverlay`, `_build_results_hero`, scrub debug kutusu varsayılan KAPALI, yarış tuş ipucu panelde):** GP dışı yarışlarda önce tanıtım kartı (pist adı/ülke/uzunluk, mini harita
      `TrackMinimap`, tur, araç, hedef, ödül, büyük BAŞLA; Enter/Space) → sonra ışıklar. Testler için
      `race_manager.skip_intro` (add_child'dan ÖNCE true); restart'ta atla. Sonuç ekranı (`_show_results`):
      podyum (ilk 3), ödüller `count_up` ile, lig kupası / kariyer ilerleme çubuğu, büyük "Sonraki Aşama".
- [x] **F — garaj 3D (BİTTİ; GaragePanel `_build_showcase` / `_refresh_showcase`, CarShowcase.zoom 0.62):** GaragePanel üstünde SubViewport'ta dönen araç; parça seçilince ilgili kök vurgulanır
      (Teker→wheels_root, Ön Kanat→front_wing_root, Arka Kanat→rear_wing_root, Motor/Gövde→chassis_root,
      ERS→floor_root; material_overlay emisyon nabzı) ve kamera o bölgeye döner.
- [x] Son kontroller YAPILDI: tüm sekmelerin ekran görüntüsü, headless 3 pist yarış (8/8 bitiriyor), gerçek kayıt
      (salt okunur) yeni alanlar olmadan sorunsuz yükleniyor. Sonra `developer`.a merge,
      kullanıcıya Türkçe özet (spec dışı kararlar dahil).

## SONRAKİ İŞ — ETKİLEŞİMLİ ÖĞRETİCİ (kullanıcı isteği 2026-11-28, arayüz bittikten SONRA)
"Arayüz düzenlemeleri bittikten sonra **başka bir dalda** oyuna öğretici ekle. Öğretici tüm mekanikleri, arabanın nasıl
sürülmesi gerektiğini **etkileşimli** öğretsin; kullanıcı **beceremediğinde geri sarsın**; **bir yarış içerisinde**
her şeyi tanıtsın." → `oyun-arayuzu` developer'a birleştirildikten sonra `developer`'dan yeni dal (ör. `ogretici`,
worktree `Documents\F1AutoRacePC_tut`). Mekanik listesi: A/D direksiyon (kademeli), otomatik gaz/fren, dış-iç-dış
yarış çizgisi, kerb/çim, understeer, savrulma + spin, S "Yavaşla" (yalnız düzlük), hava koridoru (slipstream),
otomatik Overtake/DRS, sollama/savunma, yetenek kartı kapısı, L oto çizgi, GP'de lastik/pit (P), bayraklar.
Geri sarma: adım başında araç durumunu (distance, lateral, speed, slip…) kaydet → başarısızlıkta (çim, spin, hedef
kaçırma) o noktaya ışınla (`_update_transform(true)`), kısa açıklama + tekrar dene. Ana menü / Yarış Modları'nda
"Öğretici" girişi; ilk açılışta davet. Arayüz dalındaki "Nasıl İlerlerim" (ilerleme döngüsü) özeti ayrı kalır.

## ETKİLEŞİMLİ ÖĞRETİCİ (ogretici dalı, 2026-11-28) — YAPILDI
- `GameState.make_tutorial_race_config()` → race_type **"tutorial"**, Red Bull Ring, 3 araç (oyuncu + 2 park edilmiş yardımcı),
  30 tur (bitişi director yapar). Giriş: Sıradaki Hedef şeridi (öğretici bitmemiş + hiç yarış yok → "Öğreticiye Başla"),
  Yarış sekmesi → Antrenman → "Öğretici". Bitince `GameState.complete_tutorial()` (ilk sefer +500 Para / +10 Elmas,
  `tutorial_completed` kayda yazılır).
- `scripts/tutorial/tutorial_director.gd` (TutorialDirector, RaceManager'ın çocuğu): 12 ders — start, otomatik gaz/fren,
  A/D (yeşil şerit), yarış çizgisi (sarı noktalar, apex kontrolü), kerb & çim (mavi işaret, gerçekten kerb olan bölüm
  `_find_kerb_segment`), kayma/savrulma (spin/çim = başarısız), S Yavaşla (düzlükte 40 km/s), hava koridoru (yardımcı araç
  48 m önde, pace 0.88), Overtake/DRS + sollama, yetenek kartı (`tutorial_open_card_selection`), L oto çizgi (aç→3 sn→kapa),
  Gerçek GP bilgi kartı. Her ders başında `F1Car.capture_state()`; başarısızlıkta ekran kararır, "GERİ SARILIYOR",
  `restore_state()` + `camera.snap()`, ders yeniden; 3. denemeden sonra ipucu.
- RaceManager: `tutorial_mode` (kart kapısı / görev ilerlemesi / sıralamada park araçlar kapalı), `tutorial_lock_auto_line`,
  `tutorial_director`; GameState `mission_progress_enabled` (çalışma zamanı). F1Car: `tutorial_parked` (is_out_of_play,
  fizik yok, görünmez), `set_tutorial_parked`, `capture_state` / `restore_state`.
- Test: bot öğreticiyi 12/12 bitiriyor (headless ~130 sn oyun süresi), kasıtlı hatada geri sarma çalışıyor.

## ARAÇ ANALİZİ PANELİ (arac-analiz dalı, 2026-11-28) — oyun tasarımı aracı
- Yarışta **F3** (`car_analysis` girdisi): `CarAnalysisPanel` (kendi CanvasLayer'ı, 4 Hz) ← `CarAnalysis.build(car)`
  (scripts/car/car_analysis.gd). Fizikte kullanılan değerleri kaynaklarına ayırır: Parça × Pilot (genel bonus GameState'te
  parça çarpanına katılır; `PartManager.calculate_car_stats` ile pilotsuz hâli ayrılır) × SINIR (PART_LIMITS kırpması) ×
  Kart × Süreli etki × Lastik × temiz hava / tempo / koridor-DRS + dinamik tavan 1.16x / viraj tavanı 1.18x.
  Oturum boyunca açık kalır (`CarAnalysisPanel.remember_visible`).
- Ölçüm sonuçları (2026-11-28): pilotlar etkiliyor (Monza solo: Bearman 76.9 sn → Verstappen 73.9 sn); Sv.13 parçalarda
  bile pilot bonusu sınıra takılmıyor. 12 pasif kart kendi statını değiştiriyor; Düşük Kanat −1.7 sn, Apex Ustası −1.4 sn,
  Kısa Vites −0.5 sn. **Karbon Fren** fren gücünü +%16.5 artırıyor ama otomatik pilot turda yalnız ~2.4 sn (Monza) /
  ~5.4 sn (Monaco) fren yaptığı için tur etkisi küçük (Monza ±0, Monaco −0.33 sn) → tasarım kararı bekliyor.
  Tetiklemeli / koşullu kartlar (Sollama İvmesi, Yakın Takip, Yarış Ritmi) 8 araçlı yarışta devreye giriyor.
  Kart + koridor + DRS kolayca 1.16x dinamik tavana çarpıyor (fazlası boşa gider).

## YÖN MODELİ — A/D ARACI DÖNDÜRÜR (yon-surus dalı, 2026-11-28)
- `CarPhysics.heading_model` (varsayılan true): direksiyon artık hedef yanal hız değil **yanal ivme** (dönüş) verir;
  yanal hız birikir, üst sınır `v · sin(max_heading 0.35)`; düşük hızda kilit `steer_accel = min(lateral_accel·çeviklik, v²/min_turn_radius 9 m)`.
  A/D bırakınca direksiyon yardımı yanal hızı `heading_release_decel` (20 m/sn²) ile söndürür (pist yönüne hizalar);
  AI / oto çizgi istediği yanal hızı korurken `controls.hold_lateral = true` (her tick F1Car sıfırlar).
  Yatay sürtünme (scrub) yön modelinde kapalı (yanal hareket kayma değil dönüş). Klavye rampası yön modelinde
  `F1Car.keyboard_rate_heading` 8.0 / `keyboard_release_heading` 12.0 (1x testte 3.0 uyuşuk: öğretici şeridi aşıyordu). AI: `F1AIDriver.steer_tau` 0.18 sn.
  Otomatik pilot tahmini de aynı dönüş modelini kullanır. false → eski kayma modeli (karşılaştırma için korunur).
- Yol eğriliği analitik (ofset κ/(1+κn) − n''), yarış çizgisi Catmull-Rom (deney dalından alındı).
- Ölçümler (Elit AI, 3 tur): yeni model Monaco ~−1.5 sn, Silverstone −0.8, Hungaroring −2.5 sn; AI pist dışı eskiyle
  denk (Monaco ort. 18 / eski 20, Marina Bay 7 / eski 5, oynama ±5). 10 pist + 22 araç GP: herkes bitiriyor.
  Klavye botu Gerçekçi savrulma: Monaco 3 spin (eski 3), Silverstone 0 (eski 0), Hungaroring 3 (eski 1).
  Öğretici bot 12/12. Geniş (tam genişlik) çizgi bu modelde de daha hızlı DEĞİL → kalan sebep pist geometrisi
  (virajlar kısa, keskin kırılmalar); çizgi ayarı mu 0.02 / weight_floor 0.03 korundu.
- **ÖNEMLİ TEST NOTU:** `Engine.time_scale` Godot 4'te FİZİK adımını da ölçekler (3x → dt 0.05 sn). Hızlandırılmış testler
  kaba fizikle çalışır; savrulma / sürüş ayarları **time_scale 1** (dt 1/60, gerçek oyun) ile doğrulanmalı
  (`--fixed-fps 30` headless yine de gerçek zamandan hızlı koşar).
- Savrulma tetikleyicisi düzeltildi (2026-11-28): eskiden eşik aşıldığında HER TICK sabit itki eklenirdi → 60 Hz gerçek
  oyunda 3x testlere göre ~3 kat savrulma (Gerçekçi'de klavye botu Monaco 15 spin/3 tur!). Artık sarsıntı 0.05 sn süzgeçten
  geçer, itki oran × dt (`CarOversteer.snap_gain_rate` 0.18). 1x ölçüm (klavye botu, 3 tur): yeni model Hafif Monaco 0 spin,
  Gerçekçi Monaco 3 / Silverstone 0; 1x ve 3x artık yakın (3 vs 2).
- 1x AI (8 araç, 3 tur): yeni model Monaco 66.9 sn (eski 67.3), Marina Bay 82.8 (84.4), Silverstone Elit 82.6 (83.7);
  pist dışı eskiyle aynı aralıkta.
- Son 1x ayar (klavye 8/12, snap 0.18; aç-kapa klavye botu, 3 tur): Hafif Monaco 0 spin; Gerçekçi Monaco 3, Silverstone 0,
  Hungaroring 5 spin (bot insan kadar yumuşak değil). 22 araç GP 1x: 22/22 bitirdi, spin 0.

## ÖĞRETİCİ 2 — YÖN MODELİNE GÖRE (egitim2 dalı = yon-surus + öğretici güncellemesi, 2026-11-28)
- Direksiyon dersi 3 aşamalı: (0) D basılı → araç döner (yanal hız > 3.5 m/sn), (1) bırak → direksiyon yardımı hizalar
  (|yanal hız| < 0.8), (2) yeşil şeritler o anki konumdan çizilir (sol, sonra sağ). 0/1'de çim veya 900 m süre → geri sar.
- Metinler "kayarsın" yerine "dönersin / hizalanır" (direksiyon, yarış çizgisi, kerb, kayma dersleri + ipuçları).
- Kerb dersi: en az 35 m kerb bölümü, hedef kerbin iç yarısı (1 + 0.3·genişlik); çime kısa değmek serbest, 0.6 sn'den
  uzun çim → geri sar; herhangi bir kerbe dokunmak dersi geçirir.
- Test (time_scale 1, gerçek fizik adımı): bot 12/12, geri sarma yok; çim/şerit hatalarında geri sarma çalışıyor.

## GERÇEK YOL EĞRİLİĞİ + ULAŞILABİLİR YOL TAHMİNİ + F4 PİLOT YOLU (yon-surus, 2026-11-28)
- **Kusur düzeltildi:** lastik sınırı (understeer, viraj fren gücü, savrulma, gövde duruşu, AI understeer düzeltmesi)
  eskiden `car.path_curvature` kullanıyordu = otomatik pilotun TAHMİN ettiği yolun ilk noktası. Tahmin direksiyonu
  bilmediği için oyuncu sert dönse de lastik kontrol edilmiyordu. Artık `F1Car.actual_curvature` (aracın gerçek
  hareketinden: κc/(1+κc·n) − Δ(yanal hız)/dt/v², süzgeç `CarPhysics.actual_curvature_smoothing` 0.06 sn) →
  `CarPhysics.grip_curvature(car)` (yön modelinde gerçek, eski modelde tahmin). `path_curvature` yalnız otomatik
  pilot hedef hızı / corner_limit_speed içindir. understeer_scrub 0.08 → 0.5 (limiti zorlamak bedava değil).
- **Ulaşılabilir en iyi yol** (`reachable_prediction`, yalnız MANUEL oyuncu; İKİ tahmin, hedef hızı yüksek olan seçilir:
  çizgiye geçiş ve mevcut gidişat — bırakılan araç hizalanıp ofsette kalır, "bırakıldı = çizgiye gider" varsayımı
  öğretici slip dersinde gereksiz erken frene yol açıyordu): direksiyon yarış çizgisine doğruysa
  ya da bırakılmışsa, tahmin aracın konumundan yarış çizgisine direksiyon sınırlarıyla (reach_accel_share 0.8,
  reach_preview_time 0.45) giden yolu simüle eder → dıştan gelen daha az, içte kalan (yan yana araç: side_block_*,
  7 m boyuna / 4.5 m yanal, 2.4 m pay, ilk 45 m) daha erken frenler. AI / oto çizgi eski plan tahmininde kalır
  (ulaşılabilir AI'da Monaco pist dışı 13 → 55 idi).
- **F4 Pilot Yolu** (`scripts/ui/predicted_path_view.gd`, input `pilot_path`): tahmini yol noktalı (MultiMesh küre);
  yeşil serbest, sarı viraj limitli, gri = direksiyon tahmini. Veri `F1Car.predicted_*`.
- 1x ölçüm (en iyi tur, 3 tur) developer → bu sürüm: solo oto çizgi Monaco 66.23→65.17, Silverstone 84.92→84.20,
  Hungaroring 74.22→73.35, Monza 77.28→76.45, Suzuka 85.86→84.79 (hepsi daha hızlı). Elit AI 8 araç:
  Monaco 65.32 (21 pist dışı) → 65.53 (3 pist dışı), Silverstone 83.35→83.73, Hungaroring 71.86→72.19,
  Monza 75.81→75.73, Suzuka 84.81→84.78 (gürültü ±0.4). Önceki yon-surus ölçümleri (Monaco 64.5) açıktan gelen
  bedava hızı içeriyordu. Manuel klavye botu (ulaşılabilir tahmin): Monaco 63.6, Silverstone 83.1, Hungaroring 71.7;
  Gerçekçi savrulma Monaco 11 savrulma 0 spin, Silverstone 1 / 0.

## GENİŞ YARIŞ ÇİZGİSİ + YENİ OTOMATİK PİLOT TAHMİNİ (viraj-yumusatma dalı, 2026-11-28)
- **Viraj yumuşatma denendi, YAPILMADI:** `TrackSpline.corner_tension` (statik, 0.55 korunuyor) ile ölçüldü
  (`_tmp_test/geo.gd`, yarışsız tur simülasyonu): yumuşatınca yarış çizgisinin merkeze göre kazancı AZALIYOR
  (0.55: 1.43 sn → 0.75: 1.03 → 1.0: 0.43 sn; büyük yarıçapta geniş yayın göreli faydası küçülür) ve şikanlar
  birleşiyor (Monza 8 viraj → 4). Kalibrasyon tur süresini zaten hedefe çeker.
- **Asıl sebep yarış çizgisi + tahmin + takip:**
  1) `RacingLine`: mu 0.02 → 0.0005, weight_floor 0.03 → 1.0 (klasik eşit ağırlıklı en az eğrilik çizgisi;
     simülasyonda merkeze göre 5.8 sn / %7.8 kazanç, eski çizgi 1.4 sn). `max_lat` artık statik (0.85).
  2) `CarPhysics.plan_error_decay` (true): plan izleyen araçta (AI / oto çizgi) tahmini yol = plan + başlangıç
     sapması (smoothstep, max(30 m, 0.7 sn yol) içinde söner). Eski tahmin direksiyonun anlık değerini 0.4 sn
     sürdürüyordu → çizgiyi izlemek için sürekli dönen araçta yol olduğundan keskin → gereksiz fren (geniş çizgi
     oyunda 2.5 sn YAVAŞTI). Kapı: |sapma| > plan_error_max 1.2 m ya da |plan kayması| ≥ plan_offset_max 0.1
     (sollama / savunma) → eski temkinli tahmin (ilk tur kalabalığında pist dışını önler).
  3) `F1AIDriver.tracking_v2` (true): hata çizginin ŞU ANKİ noktasına göre (ileriye nişan virajı kesiyordu,
     ort. sapma 0.8 m → 0.1 m), ileri besleme eğim (n'·v) + eğrilik (n''·v²); kazanç `tracking_gain` 2.5.
     `plan_edge_extra` 0 (sollama kayması çizgi sınırının ötesine itmez).
  4) Manuel oyuncu ulaşılabilir tahmini yalnız çizgiye `reach_error_max` 1.2 m yakınken (uzakta çizgiye sert geçiş
     tahmini fazla iyimserdi: Monaco klavye botu 9 pist dışı).
  5) Öğretici direksiyon dersi: dönüş yönü pistin geniş tarafına (araç sağ yarıda → A ile sola).
- 1x ölçüm (en iyi tur) developer → bu dal: oto çizgi Monaco 65.2→61.5, Silverstone 84.2→80.4, Hungaroring
  73.4→68.9, Monza 76.4→73.3, Suzuka 84.8→80.0. Elit AI (8 araç): Monaco 65.2→62.2, Silverstone 83.7→79.8,
  Hungaroring 72.2→68.1, Monza 75.7→72.3, Suzuka 84.8→79.7, Spa 93.2→88.1, Marina Bay 83.5→77.2,
  Bakü 84.9→78.5, Las Vegas 80.8→77.8. AI pist dışı 11 pistte toplam ~26 (developer ~4; çoğu ilk tur trafiği).
  22 araç GP 22/22, spin 0. Öğretici bot 12/12 (direksiyon dersinde 1 geri sarma: bot 220 km/s'de sert manevra).
  Manuel klavye botu: Monaco 63.5 (3 pist dışı), Silverstone 83.0, Hungaroring 70.3; Gerçekçi Monaco 29 savrulma
  / 4 pist dışı, Silverstone 15 savrulma, spin 0.
- Tur süreleri hedef sürelerin (`target_lap_time_sec`) ~%5 altında (kalibrasyon merkez çizgiye göre); istenirse
  kalibrasyon yarış çizgisine göre yapılabilir.

## ATAK TUŞU + KALKIŞ TEPKİSİ (atak dalı, 2026-11-28)
- Girdi `attack` = W / ↑ (`CarControls.attack`, `F1Car.attack_active` — oyuncu, pistte, kalkış bittikten sonra).
- **Atak (basılı):** otomatik pilot limit payı `F1Car.ATTACK_MARGIN` 1.00 (normal: manuel 0.97, oto çizgi 0.94);
  fren zarfı `ATTACK_BRAKE_ENVELOPE` 1.10 (otomatik pilot freni olduğundan güçlü varsayar → fren noktası ileri;
  gerçek fren değişmez); savrulma riski oto çizgide de tam (AUTO_LINE_RISK yok sayılır); limitte erken gaz →
  `CarOversteer` 5. tetikleyici (kullanım > attack_power_usage 0.80, gaz > %30 → arka kayar, oran attack_power_rate 3.0);
  GP lastik aşınması ×`ATTACK_TIRE_WEAR` 1.35. HUD rozeti "ATAK" (turuncu), ipucu satırı "W: Atak".
  1x ölçüm (oto çizgi, Gerçekçi, tüm tur basılı): Monaco 61.5 → 59.5, Silverstone 80.4 → 79.8 (12 savrulma),
  Hungaroring 68.9 → 67.4 (3 savrulma); spin / pist dışı yok. Oran 6.0 / eşik 0.75 denendi: 12–24 savrulma, kazanç azalır.
- **Kalkış tepkisi:** normal start'ta oyuncu aracı ışıklar sönünce Atak'a basılana kadar bekler (`_update_launch`);
  tepki ≤ 0.15 sn → ilk 3 sn ivme +%15, 0.45 sn → +%0 (doğrusal); değerlendirme MÜKEMMEL ≤0.20 / İYİ ≤0.30 / ORTA ≤0.45 / YAVAŞ.
  Basılmazsa 0.6 sn sonra bonussuz kalkış (OTOMATİK). Işıklar yanarken (ilk ışıktan sonra) basarsa ERKEN: 0.8 sn
  gecikme + ×0.85 ivme 3 sn. Sinyal `F1Car.launch_result` → RaceManager flaş mesajı ("TEPKİ 0.200 sn — MÜKEMMEL KALKIŞ +13%").
  Işık panelinde "IŞIKLAR SÖNÜNCE W / ↑". Kırmızı bayrak yeniden startında yok. AI: eski rastgele 0.05–0.22 sn, bonus yok.
  Monza 8 araç (oyuncu grid 5), kalkıştan 4 sn sonra: 0.15 sn 52.8 m (P5), 0.25 → 41.8 m, 0.35 → 36.4 m (P6),
  0.50 → 24.9 m, basmadı 21.9 m (P8), erken 6.2 m (P8).
- Öğretici: start dersi metni + "W / ↑" tuşu, otomatik gaz-fren dersine Atak ipucu.

## FİKİR LİSTESİ (kullanıcı "yapma, not et" dedi — 2026-11-28)
- **İdeal çizgi göstergesi** (F1 oyunlarındaki yarış çizgisi yardımı): önündeki 200–300 m'de çizgi; fren bölgesi
  kırmızı, viraj içi sarı, gaz yeşil; tuş / ayarla aç-kapa. Parçalar hazır: öğreticinin `_draw_racing_line`,
  F4 `PredictedPathView`.
- **Hafif direksiyon yardımı** (ayar Kapalı / Hafif / Tam): tuş bırakılınca araç pist yönü yerine yakındaki ideal
  çizgiye hizalanır; Tam = L (otomatik çizgi).
- **Klavye direksiyonunu yumuşatma:** kısa basış küçük, uzun basış tam dönüş (ince düzeltme kolaylaşsın).

## ATAK DENGESİ + YUMUŞAK KLAVYE DİREKSİYONU (atak-denge dalı = atak + bu, 2026-11-28)
- Paylar: manuel `CarPhysics.target_margin` 0.97 → 0.98; Atak `F1Car.ATTACK_MARGIN` 1.00 → 1.02 (sınırın biraz ötesi);
  oto çizgi 0.94 ve AI (min(corner_margin, target_margin) → Elit 0.97) değişmedi.
- Yumuşak klavye direksiyonu (`F1Car.keyboard_soft_steer`, yön modelinde): direksiyon tuşa basma süresiyle orantılı —
  ilk 0.06 sn %25 (anında tepki), sonra doğrusal, `key_soft_full` 0.40 sn'de tam; bırakınca 12/sn söner; yön değişince
  süre sıfırlanır. `keyboard_soft_curve(hold)`.
- 1x ölçüm (en iyi tur, 3 tur): manuel klavye botu Hafif Monaco 62.7 (önce 63.5, 3 pist dışı), Silverstone 82.9,
  Hungaroring 70.5; Gerçekçi Monaco 62.8 / 8 savrulma (önce 64.4 / 29 savrulma / 4 pist dışı).
  Manuel + Atak (Gerçekçi): Monaco 63.8 / 38 savrulma / 1 spin / 8 pist dışı (Atak'sızdan YAVAŞ), Silverstone 82.7 / 22,
  Hungaroring 70.2 / 28 → manuelde Atak gerçek risk. Oto çizgi + Atak (Gerçekçi): Monaco 59.0 / 3 savrulma,
  Silverstone 79.6 / 12, Hungaroring 67.1 / 3 → oto çizgide Atak hâlâ neredeyse risksiz (tahmin isabetli).
  Öğretici bot 12/12 geri sarmasız (yumuşak direksiyon bot taşmasını da düzeltti).

## YEREL İDEAL YOL — "HER ZAMAN EN HIZLI YOL" (ideal-yol dalı = atak-denge + bu, 2026-11-28)
- Sorun (ölçüm `_tmp_test/str.gd`, 4 strateji: ideal / içten gir-dıştan çık / iç-iç / hep dışta + `teori` modu):
  manuel oyuncuda otomatik pilot "girdiğin çizgiden çıkarsın" varsayıyordu → içten girip dıştan çıkan, teoride idealden
  0.05–0.5 sn yavaşken oyunda 2–2.5 sn yavaştı; Silverstone'da "hep dışta" idealden bile hızlı çıkıyordu (tahmin kusuru).
- Kullanıcı kararı: oyun her zaman en hızlı yolu varsayar; otomatik açılma yok; oyuncu sapar (ör. iç-iç) ise sonucu
  fizik belirler (understeer / savrulma / spin).
- `scripts/track/local_ideal_path.gd` (`LocalIdealPath`): RacingLine'ın en az eğrilik Gauss-Seidel güncellemesi,
  aracın önündeki 40 noktalık (~7 m ızgara, ~275 m) açık uçlu bölümde: ilk iki nokta aracın konumu + yönü (yanal hız / hız),
  son iki nokta global çizgi; |n| ≤ max_lat; ilk 45 m yan yana araç bandı. Her tick sıcak başlangıçla 8 iterasyon
  (başlangıçta 160; uç sapması > 2.5 m → 40). Ölçüm: ort. 0.35 ms / tick (en kötü 5–9.5 ms, yarış başı tam çözüm).
  `RacingLine` son kademe geometrisini (`geo_cx/cz/rx/rz/w`) saklar.
- `F1Car._update_local_ideal()` (oyuncu, plan yok) → `CarPhysics.compute_target_speed`: `local_ideal_path` (true)
  iken manuel oyuncuda çizgiye-geçiş adayı yerine yerel ideal yol; mevcut gidişat yalnız daha hızlıysa. F4 seçilen yolu gösterir.
  `F1Car.conservative_prediction` → eski tahmin; öğretici direksiyon + kerb derslerinde açık (kasıtlı çizgi dışı).
- 1x (manuel klavye botu, Hafif; önce → sonra): Silverstone ideal 83.2 → 82.1, içten-dıştan 85.3 → 82.6, iç-iç 88.3 → 84.6
  (6 savrulma), hep dışta 80.9 → 83.3 (4 pist dışı); Hungaroring ideal 70.6 → 70.9, içten-dıştan 73.0 → 69.9, iç-iç 76.2 →
  72.4 (6 savrulma), hep dışta 76.5 → 79.0 (9 pist dışı); Monza ideal 74.3 → 75.0, içten-dıştan 76.2 → 73.4, iç-iç 77.8 →
  74.5 (4 savrulma), hep dışta 75.9 → 79.2 (4 pist dışı). (İdeal çizgiyi izleyen BOT bazı pistlerde içten-dıştan botundan
  yavaş: bot ileriye nişanla çizgiyi kesiyor — bot kusuru.)
  Manuel bot: Monaco 62.5 (pist dışı 3 → 0), Silverstone 82.3, Hungaroring 70.8; Gerçekçi Monaco 62.7 / 2 savrulma (önce 8);
  manuel + Atak Gerçekçi Monaco 63.8 → 61.2 (spin 1 → 0, pist dışı 8 → 1, 38 savrulma). Oto çizgi + Atak, AI, GP 22/22
  değişmedi; öğretici 12/12 geri sarmasız.

## GÜÇLENDİRMELER: RAKİP KARTLARI, ETKİ GÖSTERGESİ, LASTİK AŞINMA ORANI, KAYMA KAYBI (guclendirme dalı, 2026-11-28)
- **Rakipler kart alır:** her AI aracının kendi `CardEffectManager`'ı (RaceManager kurulumunda; öğreticide yok;
  `RaceManager.ai_cards_enabled` statik anahtar). Kart kapısından geçince `SkillCardDatabase.roll_card_choices(1, 0)` ile
  RASTGELE 1 kart (seçim yok; GP'de yalnızca kart turlarında ilk kapı) — `_check_ai_card_gates()`. Sollama İvmesi
  (`_on_ai_overtake`) ve Yarış Ritmi (`_on_car_lap_completed`) rakiplerde de tetiklenir. Oyuncunun hemen önündeki /
  arkasındaki rakip kart alırsa flaş: "ÖNÜNDEKİ VERSTAPPEN → Alçak Kanat (EPİK)".
- **Kart etki özeti (canlı):** Aktif Yetenekler panelinde `_card_effect_label`: "Hız +3% • Viraj +9% • Lastik aşınması -14%"
  (koşullu kartlar temiz hava / yakın takipte anında görünür).
- **GP lastik aşınma oranı:** lastik başlığında "ORTA • %99 • Aşınma %3.6/tur" (+ "ATAK"); `F1Car.get_tire_wear_rate_per_lap()`.
- **Kayma hız kaybı:** `CarOversteer.slide_decel` (statik) 16 → 32 (kayma başı ~10 → ~19 km/s). Manuel + Atak Gerçekçi:
  Monaco 61.2 / 62.6 / 63.6 sn (16 / 32 / 48), Silverstone 82.0 / 82.6 / 82.8 → 32'de kayan sürücü Atak'tan kazanmaz.
  Oto çizgi + Atak (az kayar) neredeyse aynı: 59.1 / 80.0 / 67.4.
- **Kart ölçümleri** (`_tmp_test/cardfx.gd`, `cardrace.gd`): 16 kartın hepsi doğru çarpanı değiştirir ve F1Car fiziğinde
  kullanılır. Tek araç Silverstone EFSANEVİ (kartsız 80.41): Temiz Hava −2.87 sn, Apex Ustası −1.78, Alçak Kanat −1.52,
  Yarış Ritmi −1.07 (3 turda), Lastik Yönetimi −0.93, Kısa Vites −0.51, Hassas Direksiyon −0.29, Karbon Fren −0.08
  (hâlâ zayıf), Süspansiyon / ERS / Derin Koridor 0 (koşul yok). Trafikte (8 araç): Derin Koridor koridor hızı 316 → 322 km/s,
  Gelişmiş DRS açılma başı 2.8 → 4.2 sn, Sollama İvmesi tetiklenir, Yakın Takip viraj ×1.045. Rakip kartları: 3 turda
  42 kart (7 × 3 × 2), Elit AI en iyi Silverstone 80.27 → 79.68, Monaco ~61.6 → 60.56. GP 22/22, öğretici 12/12.

## KART DENGESİ: ERS Q TUŞU, KARBON FREN, LASTİK YÖNETİMİ (kart-denge dalı, 2026-11-28)
- **ERS Tam Güç** artık şarj: kart alınınca `CardEffectManager.ers_charges`'a eklenir (birikir); oyuncu **Q** (`ers_boost`,
  physical 81) ile kullanır (`use_ers`: en güçlü şarj; ERS aktifken basılırsa süresine EKLENİR, güç büyük olan).
  Rakipler şarjı uzun düzlüğün başında kullanır (`RaceManager._update_ai_ers`: önündeki 0/100/200 m düz, hız > 45 m/sn).
  HUD: "ERS HAZIR [Q] ×2", ipucu satırı "Q: ERS". Ölçüm: 3 EFSANEVİ şarj Silverstone yarış toplamı −1.23 sn (~0.4 sn / kullanım).
- **Karbon Fren:** değerler 0.04–0.16 → 0.06–0.22; fren bölgesi bitince 1.2 sn (CORNER_EXIT_TIME) çıkış ivmesi
  +kart payı × `F1Car.CARD_EXIT_ACCEL_FACTOR` (1.0). Ölçüm (EFSANEVİ): Silverstone −0.08 → −0.70 sn, Monaco −1.12 sn.
- **Lastik Yönetimi:** `CardEffectManager.tire_wear_active` (RaceManager: GP) kapalıyken (kısa yarış) aşınma azaltması
  × `TIRE_WEAR_TO_GRIP` 0.10 ek viraj tutuşuna dönüşür (EFSANEVİ: +2.2 + 2.2 = +4.4%). Silverstone −0.93 → −1.60 sn.
  Panelde "Lastik aşınması" yalnız GP'de gösterilir.
- Rakipler 3 turda aldıkları ERS şarjlarının hepsini kullandı; GP 22/22, öğretici 12/12.
- ERS süresi (2026-11-29): 3.0–4.2 sn → 22 / 32 / 38 / 41 / 44 sn — bir şarjın kazancı aynı nadirlikte Temiz Hava
  Temposu kartının tur başına kazancına eşit (Silverstone: SIRADAN 0.87 / 0.74, EPİK 1.73 / 1.83, EFSANEVİ 2.90 / 2.87 sn).

## HIZ TAVANI 360 + YUMUŞAK SINIR, KART DENGESİ BANDI, RAKİP PİLOT PASİFLERİ (denge-tavan dalı, 2026-11-29)
- **Hız:** sert kesme kalktı. `F1Car.soft_speed_cap`: 360 km/s'ye kadar aynen, 360–380 fazlanın %50'si, 380 üstü %25'i,
  güvenlik 400 (`SOFT_CAP_*`). Güvenlik çarpanları: `MAX_DYNAMIC_SPEED_MULT` 1.40, kart hız `MAX_TOP_SPEED_MULT` 1.30,
  kart ivme `MAX_ACCEL_MULT` 1.40. Monza: kartsız en yüksek 306 km/s; Alçak Kanat + Temiz Hava + ERS → 365 km/s
  (eskiden ~358'de kesilirdi). HUD 8. vites üstü 400; F3 analiz satırı "Yumuşak sınır (360+ km/s)".
- **Kart dengesi (EFSANEVİ, tek araç, tur kazancı; Silverstone / Monza):** Apex 1.78 / 0.70, Alçak Kanat 1.53 / 1.82,
  Kısa Vites 1.49 / 0.64 (ivme 0.095 → 0.32), Karbon Fren 1.52 / 0.68 (`CARD_EXIT_ACCEL_FACTOR` 1.0 → 2.6),
  Hassas Direksiyon 1.64 / 1.05 (yeni viraj +0.8–3.5%), Lastik Yönetimi 1.60 / 0.59, Yarış Ritmi 1.07 / 0.80 (3. turda,
  turla artar), Temiz Hava 2.18 / 1.63 (değerler ×0.75), ERS tek kullanım 2.17 / 2.63 (süre 17/25/29/32/34 sn).
  Önce 0.3–2.9 sn arası; şimdi Silverstone'da her zaman çalışanlar 1.5–1.8 bandında. Monza düzlük pisti: viraj / fren
  kartları doğal olarak küçük, hız kartları büyük. Koşullu trafik kartlarına dokunulmadı (mekanizmaları doğrulanmıştı).
- **Rakip pilot pasifleri:** `RaceManager._ai_driver_stats(entry)` → nötr parçalar + `DriverDatabase` özel pasifleri
  (yalnız `driver_*`; genel stat bonusu yok, tempo yine `skill_pace`). 8 araç Silverstone: Leclerc 31 çıkış ivmesi,
  Piastri sollama ivmesi, Hülkenberg kalkış, Alonso / Gasly koridor. (`_notify_driver_passive` HUD bildirimi yalnız oyuncu.)
- Regresyon: öğretici 12/12, GP 22/22, manuel Monaco 62.4, Elit AI (kartlı) Monaco 60.2 / 8 pist dışı.

## GAMEPAD + ZAMANA KARŞI / HAYALET (gamepad-hayalet dalı, 2026-11-30)
- **Gamepad:** autoload `PadInput` (scripts/autoload/pad_input.gd, UiFx'ten sonra). Son girdi cihazını izler
  (`using_gamepad`, `device_changed`), `hint(action)` ekran tuş adı (klavye "L" / kol "Y"). Kol modunda tüm butonlar
  odaklanabilir (UiKit butonları normalde FOCUS_NONE) + sarı odak çerçevesi; odak yoksa / arkada kaldıysa en üst katmandaki
  (CanvasLayer, sonra tam ekran fareyi tutan overlay = "screen blocker") PRIMARY/GOLD ya da `pad_default` butona geçer;
  D-pad odağı açık pencerenin dışına kaçarsa geri alınır. `pad_key` meta'sı yeniden kurulan ekranda aynı öğeye döner,
  `pad_skip` meta'sı odaktan hariç tutar. Fareyle tıklanan paneller `PadInput.make_clickable(control, callback)`
  (garaj parçası / pilot kartı: A seç, seçiliyken A tak/aktif yap; lig kartı; ana menü çipleri).
  Godot varsayılanında ui_accept/ui_cancel'da kol yok → PadInput A/B ekler. Yarışta `PadInput.focus_blocker = RaceManager`
  (`pad_focus_blocked()`: yarış akarken odak kapalı; duraklatma / kart / brifing / sonuç / tanıtımda açık).
- Kol düzeni (project.godot): sol çubuk X + D-pad ←→ direksiyon, RT / D-pad ↑ Atak, LT / D-pad ↓ Yavaşla, X ERS, Y Oto çizgi,
  LB Pit, RB Pilot yolu (F4), Back Araç analizi (F3), Start Duraklat. Kart seçimi: ←/→ + A, Y yenile. Tanıtım/öğretici: A.
- Analog direksiyon (`F1Car`, `PadInput.using_gamepad`): hedef = işaret·|eksen|^`PAD_STEER_EXPONENT` 1.25 (eylem ölü bölgesi
  0.2 sonrası), oran `PAD_STEER_RATE` 14; klavyenin basma süresi yumuşatması kolda yok.
- **Zamana karşı** (race_type `"time_trial"`, `GameState.make_time_trial_race_config(pist)`): Yarış sekmesi → Antrenman →
  "Zamana Karşı" (`TimeTrialPanel`, 25 pist + rekor). Tek araç (grid 2 kurulur, yalnız oyuncu kalır, pole), 999 tur,
  kart / görev / ödül yok, kart paneli gizli, tur etiketi "TUR n". `TimeTrialController` (RaceManager çocuğu,
  process_physics_priority 10 → araç fiziğinden sonra örnek): Tur 1 ÇIKIŞ TURU (süre yok, hayalet/fark yok); zamanlı
  turlarda çim = GEÇERSİZ. Rekor `GameState.time_trial_records` {pist: {time, date, driver}} (kayda yazılır,
  `submit_time_trial_lap`). Hayalet `GhostData` (30 Hz örnek: t, tur içi d, x/y/z, yaw, pitch, gövde açısı) →
  `user://ghosts/<pist>.json` (kayıttan ayrı; pist uzunluğu farkı > 0.5 m → geçersiz; testlerde `GhostData.ghost_dir`
  değiştir!). `GhostCar`: tasarımlı F1CarVisual, tek renk yarı saydam mavi, oyuncuya yakınken daha saydam, çarpışma yok.
  HUD: REKOR / SON TUR / canlı FARK (aynı mesafede zaman farkı, yeşil önde / kırmızı geride).
- Test (Linux: `~/Applications/godot/Godot_v4.7.2-stable_linux.x86_64`): Red Bull Ring oto çizgi, aynı sürüşte hayalet
  farkı ±0.002 sn (deterministik), rekor 63.60; kol simülasyonu (menü odağı, panel içinde kalma, B kapatır, analog
  0.3/0.6/1.0 → 0.07/0.42/1.0, RT atak, Start duraklat + "Devam Et" odak); normal lig yarışı 8 araç + kartlar sorunsuz.

## KART SEÇİMİ SÜRERKEN — online hazırlığı (kart-surerken dalı, 2026-11-30)
- Karar: kart kapısında yarış **donmaz** (online'da 8 oyuncu = tur başına 8 donma, kötüye kullanım). Normal yarış / GP / lig /
  kariyer: aynanın altında kompakt şerit (`CardSelectionOverlay.drive_mode`, `CARD_SIZE_DRIVE`, `DRIVE_STRIP_TOP`), geri sayım
  `RaceManager.CARD_DECISION_SECONDS` 8 sn (fizik tick'iyle: `sim_tick` / `_card_offer.deadline_tick`); süre dolunca en yüksek
  nadirlik (eşitlikte ilk) otomatik. Şerit açıkken anlık mesajlar aşağı kayar (`_set_flash_box_below_cards`).
  Yalnız öğretici dondurur (`_open_card_selection(gate, lap, freeze=true)`; tam ekran eski görünüm).
- Tuşlar (sürüş modu): klavye 1/2/3, R yenile; kol **X/A/B = kart 1/2/3, Y yenile** (D-pad direksiyonda kalır; overlay `_input`'ta
  olayı yutar → X'in ERS'i / Y'nin oto çizgisi tetiklenmez). ESC duraklatma çalışır; duraklatmada şerit gizli ve girdi almaz.
- Yeni kapı gelirse / oyuncu bitirirse / kırmızı bayrak → açık teklif otomatik seçimle kapanır.
- **Karar olayı** (tek giriş): `RaceManager.submit_card_decision({car_id, tick, lap, gate, rerolls, kind: pick|auto|reroll, index})`
  → kuyruğa (`_pending_card_decisions`), bir sonraki fizik tick başında `_apply_card_decision` (donmuşsa hemen). Yerel UI, AI
  (`_check_ai_card_gates`) ve ileride ağ aynı yolu kullanır; oyuncu kararı açık teklifle (lap/gate/rerolls) eşleşmezse yok sayılır.
- **Deterministik teklif:** `SkillCardDatabase.make_offer_rng(race_seed, car_id, lap, gate, reroll)`; `roll_card_choices(.., rng)`.
  Yenilemeler zincirli (`_build_card_offer`: her yenileme öncekinin kartlarını dışlar). `race_config["race_seed"]` (verilmezse
  rastgele; online'da sunucu verir). Aynı tohum → iki koşuda aynı 10 teklif (doğrulandı). Rakip = 1 kart, VIP 0.
- Henüz deterministik OLMAYAN: kapı geçişi `_process`'te algılanıyor (fizik tick'ine taşınmalı), ışık sönme gecikmesi `_rng`.
- Test: Silverstone 8 araç 5 tur, 10 teklif, `paused_while_open=0`, otomatik seçim tam 480 tick, 1/2/3 / R / kol X doğru kart,
  X'te ERS tetiklenmedi, 8/8 bitiş; öğretici kart dersi donup 1 ile kapanıyor; zamana karşı kart açmıyor.

## ONLINE YARIŞ (online dalı, 2026-12-01)
- Kullanıcı kararları: Steam App ID HENÜZ YOK → önce Steam'den bağımsız ENet; model **lobi sahibi sunucu** (listen server);
  **2–8 oyuncu, boş yerler AI** (toplam 8 araç). Online yarış para ödülü verir, kupa / kariyer ilerlemesi vermez.
- Autoload **`NetSession`** (scripts/autoload/net_session.gd, PadInput'tan sonra). Tüm RPC'ler bu düğümde (/root/NetSession);
  yarış içi olaylar `race_handler`'a (online RaceManager) iletilir. Taşıma YALNIZCA `_create_server_peer` / `_create_client_peer`
  (ENet, port 24680/UDP). Lobi: `host(port)`, `join(ip, port)`, `leave()`, `players` {peer_id: {name, short_name, renkler, design,
  status lobby|race}} (host `_sanitize_info` ile temizler), `lobby_settings` {track_id, total_laps}, PROTOCOL_VERSION uyuşmazsa ret.
  `start_race()` (host, herkes lobide): `build_online_grid` insanlar (`car_id` = `net_<peer>`) + lig AI'si, tohumla karışık grid,
  `race_type "online"`, `race_seed`, `online_grid` → herkes `GameState.launch_race`.
- Yarış: her oyuncu KENDİ aracını kendi makinesinde simüle eder (gecikmesiz); host ayrıca AI'ları. Diğer araçlar
  **proxy** (`F1Car.net_proxy`): fizik yok, `net_proxy_step` alınan durumları 0.1 sn gecikmeli tampondan interpolasyonla uygular
  (paket yoksa 0.25 sn ileri tahmin). Durum `net_pack_state` (toplam mesafe, yanal, hız, gövde açısı, direksiyon, bayraklar, tur,
  bitiş/en iyi/son tur, yanal hız) 30 Hz güvenilmez-sıralı (`NET_SEND_EVERY` 2); güvenlik: istemci yalnız kendi aracını, host AI'ları
  gönderebilir. Yerel aracın temas / bloklama / koridor hesabı proxy'leri okur (yalnız kendi aracını değiştirir).
  1 sn'den uzun paket gelmeyen proxy **hayalet** (`net_stale` → `is_out_of_play`, yarı saydam) — donan oyuncu kimseyi kilitlemez.
- Start: herkes sahneyi yükleyince (`report_race_ready`, en fazla 15 sn) host `_rpc_begin_lights(gecikme)`; host sönünce
  `send_lights_out`, istemciler 5 ışıkta bekler. Bitiş `send_finished` (güvenilir), kart alımı `send_card_taken` (bildirim).
  Kopan oyuncu → aracı DNF "Bağlantı koptu"; host koparsa tüm proxy'ler DNF, oyuncu tek başına bitirebilir.
  Online'da duraklatma yarışı durdurmaz (yalnız menü), yeniden başlatma yok; menüden çıkmak lobiden ayrılmaktır.
  Sonuç ekranı "LOBİYE DÖN" → menü lobiyi açık açar (`_exit_tree` → `report_in_lobby`); host yalnız herkes lobideyken başlatır.
- Arayüz: Yarış sekmesi → "ONLINE YARIŞ" kartı → `OnlineLobbyPanel` (ad, Lobi Kur + port, Katıl + IP; lobide oyuncu listesi,
  LOBİ SAHİBİ / HAZIR / YARIŞTA, host için pist + tur seçimi ve YARIŞI BAŞLAT, host'un yerel IP'leri).
- Test (iki headless süreç, 127.0.0.1, gerçek zamanlı — `--fixed-fps` KULLANMA, iki süreç farklı hızda koşar): Silverstone /
  Monza 8 araç; aynı anda iki tarafın konum farkı 3–16 m (interpolasyon tamponu), bitiş sırası ve süreleri iki tarafta aynı
  (0.17 sn içinde 3 araçlık bitiş dahil); menü → lobi → start akışı; yarış ortası kopma → host'ta DNF; donan istemci → hayalet,
  host takılmaz. Pencereli yarış ekran görüntüsü alınamadı (ekran kilitliydi). Tek oyunculu yarış etkilenmedi.
- **STEAM'E GEÇİŞ (App ID gelince):** GodotSteam GDExtension (Godot 4.7 uyumlu sürüm) + `steam_appid.txt`; `_create_server_peer` /
  `_create_client_peer` → `SteamMultiplayerPeer` (create_host / connect_to_lobby); lobi: `Steam.createLobby` (arkadaşlara açık,
  8 kişi), davet `activateGameOverlayInviteDialog`, katılma `join_requested` / `lobby_joined`; IP alanları yerine "Arkadaşını Davet Et"
  + lobi listesi; oyuncu adı `Steam.getPersonaName()`. Steam Relay NAT'ı çözer (port açmak gerekmez). Test için App ID 480.
- Bilinen eksikler: kapı geçişi `_process`'te (tam determinizm için fizik tick'ine taşınmalı); istemcide host AI'larının bitiş
  bildirimi sonuç ekranı hesaplandıktan sonra gelebilir (tahmini süre görünür); oyuncu aracı istemci-otoritatif (hile koruması orta:
  host yalnız kimlik doğrular, hız / konum makullüğü kontrolü yok); oturum ortası yeniden bağlanma yok.

## PİLOT SEVİYELERİ (pilot-zorluk dalı, 2026-12-01)
- Kullanıcı isteği: 5 seviye (Çaylak/Amatör/Kulüp/Profesyonel/Elit) yerine 3 güçlü seviye; İmmortal Atak tuşu gibi.
- `F1AIDriver.SKILL_LEVELS`: beceri 0–0.4 **Profesyonel** (viraj payı 0.955–0.965, çizgi %90–96, hata 0.010/sn),
  0.4–0.8 **Elit** (0.97–0.98, çizginin tamamı, 0.004), 0.8–1 **İmmortal** (`always_attack`: F1Car `attack_active` → ATTACK_MARGIN
  1.02, geç fren zarfı ×1.10, limitte gazla arka kayma, lastik ×1.35; hata 0.002). Pit / bitiş / yarış dışında Atak kapalı.
- Lig: Bronz/Gümüş/Altın Profesyonel, Platin/Elmas Elit, Usta/Şampiyon İmmortal. Kariyer: aşama 1–12 Pro, 13–24 Elit, 25–30 İmmortal.
  Takım farkı (±0.06) `clamp_skill_to_level` ile seviye içinde kalır (grid tek seviye).
- Ölçüm (Silverstone 3 tur, oyuncu stok araç oto çizgi): Bronz AI bitişleri eskiden 250–262 sn → şimdi 244–258;
  Monaco İmmortal en iyi tur ~54 sn (Elit ~59). Savrulma yok (0 spin).

class_name F1Car
extends Node3D
## F1 AutoRace PC — Oyuncu ve AI araçları için ortak F1 araç kontrolcüsü.
##
## Araç TrackSpline üzerinde ilerler (distance_on_track) ve -1.0 (sol kenar) .. +1.0 (sağ kenar)
## arasında serbest, şeritsiz yatay konuma sahiptir (lateral_pos).
##
## GÜNCELLEME SIRASI (sahne/yarış yöneticisi her karede):
##   1) tüm araçlar için process_car_interactions(cars, delta)
##   2) tüm araçlar için physics_step(delta, cars)
## Araç kendi _process'ini kullanmaz; böylece 22 araçta sıra deterministik ve hızlıdır.
##
## GERÇEKÇİ F1 DEĞERLERİ:
##   Seviye 1 araç düzlükte ~315 km/s, Overtake/DRS ile ~332 km/s, hava koridorunda +%3.
##   Viraj hızları pist geometrisinden (v = sqrt(tutuş · yarıçap)) gelir; tutuş her pist için
##   Seviye 1 aracın pistin hedef tur süresini (60–90 sn) tutturacağı şekilde kalibre edilir.
##
## AŞAMA 5 — YETENEK KARTLARI:
##   card_manager (yalnızca oyuncu) her karede güncellenir; çarpanları gerçekçi F1 tavanlarıyla
##   uygulanır. Kart + hava koridoru + DRS toplamı 360 km/s üstünde yumuşak sınırla azalır (en fazla 400),
##   yumuşak hız sınırı: 360 km/s üstü azalan getiri (SOFT_CAP_*), güvenlik tavanı 400 km/s.
##
## AŞAMA 6 — PARÇALAR:
##   Oyuncu aracı setup() içinde GameState.calculate_base_car_stats() (PartManager) çarpanlarını yükler:
##   top_speed_mult (0.970 → 1.055), accel_mult, corner_grip_mult, late_braking_bonus,
##   lateral_agility_mult, ers_duration/power/cooldown_mult, slipstream_mult, contact_loss_mult,
##   tire_wear_mult, kerb_loss_mult. AI araçları nötr (1.0) orta sıra referansıdır.
##
## AŞAMA 7 — PİLOTLAR:
##   Pilotun genel bonusu + stat eklemeleri GameState tarafından _part_* çarpanlarına katılır.
##   Özel pasifler (driver_*): temiz hava temposu, start kalkışı, sollama sonrası ivme, bordür/temas,
##   koridor, Overtake süresi/beklemesi, lastik. Geç frenleme fren gücünü artırır; fren bölgesi
##   bitince 1.2 sn viraj çıkışı ivmesi verir. Viraj çarpanı toplamı 1.18x, hız: 360 km/s üstü yumuşak sınır.
##   Parça hızı kalibre azami hıza çarpılır; kart + DRS + koridor yumuşak sınırı (360 km/s üstü azalan getiri) aynen geçerlidir.
##
## TURN-PHYSICS (dönüş fiziği + yüzeyler):
##   Pist üstü hız ve yatay hareket CarPhysics'te (scripts/car/car_physics.gd, @export ayarlar).
##   Araç CarControls (throttle / brake / steer) ile sürülür: gaz ve fren otomatik pilottan
##   (ileri tahmin + gerçek yay yarıçapı) gelir; oyuncu direksiyonu ve düzlükte "Yavaşla" (S / ↓) verir.
##   Yüzey: |lat| <= 1 asfalt, kerb bandı (pist verisi), ötesi çim; pist sınırında bariyer.
##   physics_step yalnızca sabit tick'te (_physics_process) çağrılır; görsel update_visual ile
##   _process'te iki tick arasında interpolasyonla çizilir (fizik görselden bağımsız, deterministik).

signal lap_completed(car: F1Car, completed_lap: int, lap_time: float)
## turn-physics: yüzey değişti (CarPhysics.Surface).
signal surface_changed(car: F1Car, surface: int)
## turn-physics: titreşim yoğunluğu değişti (0 = yok, kerb ~0.35–1, çim ~1–1.6). Kamera/görsel dinler.
signal kerb_rumble(car: F1Car, intensity: float)
## turn-physics: araç pisti terk etti (kerb'in ötesi, çim). İleride "track limits" cezası için.
signal track_limits_exceeded(car: F1Car, distance: float, side: int)
signal overtake_completed(car: F1Car, target_car: F1Car)
signal overtake_mode_triggered(car: F1Car)

# ==============================================================================
# FİZİK SABİTLERİ (gerçek F1 oranları)
# ==============================================================================
const BASE_TOP_SPEED_KMH: float = 315.0
const MIN_TOP_SPEED_KMH: float = 300.0
const MAX_TOP_SPEED_KMH: float = 328.0
const BASE_LAUNCH_ACCEL: float = 11.5          # m/sn² — 0-100 km/s ≈ 2.6 sn
const ACCEL_CURVE_EXPONENT: float = 2.2
const DRAG_ASYMPTOTE_FACTOR: float = 1.06       # ivme eğrisinin sıfırlandığı hız / azami hız
const MIN_ACCEL: float = 0.35
const BASE_BRAKE_DECEL: float = 41.0           # m/sn² ≈ 4.2 g
const MIN_CORNER_SPEED: float = 22.0           # m/sn ≈ 79 km/s (en yavaş firkete)
const FLAT_OUT_SPEED: float = 999.0
## Viraj tutuşu: a_yanal(v) = MEKANİK + aero · v² (gerçek F1 gibi hızla artan yere basma kuvveti).
## Yavaş virajlar ~2.8 g mekanik tutuşla, hızlı virajlar 4.5–5 g aero tutuşla alınır.
const MECHANICAL_GRIP: float = 27.0            # m/sn²
const AERO_MAX: float = 0.03
const GRIP_MIN: float = 8.0
const GRIP_MAX: float = 95.0
const FINISHED_PACE_FACTOR: float = 0.72       # soğuma turu temposu

const CAR_LENGTH: float = 5.4
const KERB_SPEED_FACTOR: float = 0.985

# Yatay sürüş, kerb kaybı, fren ivmesi, yüzeyler: CarPhysics (@export, resources/car_physics_default.tres).

# Etkileşimler
const INTERACTION_RANGE: float = 35.0
const SLIP_MIN_GAP: float = 6.0
const SLIP_MAX_GAP: float = 30.0
const SLIP_LATERAL: float = 2.3
const SLIP_TOP_BONUS: float = 0.03
const SLIP_ACCEL_BONUS: float = 0.05
const OVERTAKE_MIN_GAP: float = 4.5
const OVERTAKE_MAX_GAP: float = 16.0
const OVERTAKE_LATERAL: float = 3.0
const OVERTAKE_MAX_CURVATURE: float = 0.35
const OVERTAKE_CHARGE_TIME: float = 0.65
const OVERTAKE_DURATION: float = 3.0
const OVERTAKE_TOP_BONUS: float = 0.055
const OVERTAKE_ACCEL_BONUS: float = 0.09
const OVERTAKE_COOLDOWN: float = 5.0
const BLOCK_MIN_GAP: float = 0.5
const BLOCK_MAX_GAP: float = 5.5
const BLOCK_LATERAL: float = 2.05
const CONTACT_LONG: float = 4.5
const CONTACT_LATERAL: float = 2.05
const CONTACT_SPEED_LOSS: float = 0.22          # temas süresince saniyede hız kaybı oranı
const OVERTAKE_DETECT_MARGIN: float = 3.0       # sollama sayımı için önde/arkada kesinlik payı

# Yetenek kartı tavanları ve hava durumu bayrakları (Aşama 5)
const MAX_DYNAMIC_SPEED_MULT: float = 1.40     # kart + hava koridoru + DRS toplamı (güvenlik; asıl sınır yumuşak eğri)
## YUMUŞAK HIZ SINIRI (2026-11-29): boostlar 360 km/s'ye kadar tam etkili; 360–380 fazlanın %50'si, 380 üstü %25'i;
## güvenlik tavanı 400. Boost bitince araç hava direnciyle süzülerek normal hızına iner (fill_auto_controls).
const SOFT_CAP_START_KMH: float = 360.0
const SOFT_CAP_MID_KMH: float = 380.0
const SOFT_CAP_HARD_KMH: float = 400.0
const ABSOLUTE_MAX_TOP_SPEED_KMH: float = SOFT_CAP_HARD_KMH
const CLEAN_AIR_RANGE: float = 25.0             # önünde bu mesafede araç yoksa "temiz hava"
const CLOSE_FOLLOW_RANGE: float = 20.0          # önündeki araca bu mesafede "yakın takip"
const AIR_LANE_LATERAL: float = 4.5             # "önünde" sayılması için yanal fark (m)

# Zamanlama (canlı fark hesabı için kontrol noktaları)
const TIMING_SPACING: float = 10.0
const TIMING_OFFSET: float = 400.0

## Parça + pilot (genel bonus) birleşik fizik çarpanlarının güvenlik sınırları (Aşama 6–7).
## GameState gerçekçi aralık üretir; bu sınırlar bozuk/elle girilmiş veriye karşı son korumadır.
## Sv.1 Sıradan + Bearman ≈ 0.972x düzlük (~306 km/s) … Sv.13 Efsanevi + Verstappen ≈ 1.09x (~343 km/s);
## kart + DRS + koridor dahil: 360 km/s üstü yumuşak sınır (SOFT_CAP_*).
const PART_LIMITS: Dictionary = {
	"top_speed_mult": [0.95, 1.12],
	"accel_mult": [0.92, 1.22],
	"corner_grip_mult": [0.97, 1.12],
	"late_braking_bonus": [-0.05, 0.40],
	"lateral_agility_mult": [0.88, 1.32],
	"ers_duration_mult": [0.90, 1.27],
	"ers_power_mult": [0.92, 1.20],
	"ers_cooldown_mult": [0.80, 1.10],
	"slipstream_mult": [0.92, 1.15],
	"contact_loss_mult": [0.65, 1.15],
	"tire_wear_mult": [0.75, 1.10],
	"kerb_loss_mult": [0.65, 1.15],
}
## Viraj hızı çarpanlarının toplam tavanı (parça × pilot × kart × temiz hava): gerçekçi F1 sınırı.
const MAX_TOTAL_CORNER_MULT: float = 1.18
## Geç frenleme sonrası viraj çıkışı: süre ve ivme katsayısı (ivme × (1 + pilot geç fren × katsayı)).
const CORNER_EXIT_TIME: float = 1.2
const CORNER_EXIT_ACCEL_FACTOR: float = 0.25
## Karbon Fren kartı: fren bölgesi bitince CORNER_EXIT_TIME boyunca çıkış ivmesi = kartın geç frenleme payı × bu.
const CARD_EXIT_ACCEL_FACTOR: float = 2.6
## Pilot pasif bildirimlerinin (telemetri etiketi) en kısa tekrar aralığı.
const DRIVER_PASSIVE_NOTIFY_INTERVAL: float = 6.0

static var _calibration_cache: Dictionary = {}

# ==============================================================================
# KİMLİK
# ==============================================================================
var car_id: String = ""
var driver_name: String = ""
var short_name: String = ""
var team_name: String = ""
var team_color: Color = Color(0.88, 0.02, 0.0)
var grid_position: int = 0
var is_player: bool = false
var ai_driver: F1AIDriver = null

# ==============================================================================
# DURUM
# ==============================================================================
var distance_on_track: float = 0.0
var total_distance: float = 0.0
var current_lap: int = 1
var lateral_pos: float = 0.0
var lateral_velocity: float = 0.0               # m/sn (pozitif = sağa)
var current_speed: float = 0.0                  # m/sn (HUD: current_speed * 3.6 km/s)
var steer_input: float = 0.0

var is_braking: bool = false
var is_on_kerb: bool = false
var is_blocked: bool = false
var is_in_slipstream: bool = false
var slipstream_intensity: float = 0.0
var is_in_contact: bool = false
## Önünde 25 m içinde (aynı hatta) araç yok.
var is_clean_air: bool = true
## Önündeki araca 20 m içinde (aynı hatta) yakın takip.
var is_close_following: bool = false

var overtake_charge: float = 0.0
var is_overtake_mode: bool = false
var overtake_timer: float = 0.0
var overtake_cooldown: float = 0.0
var overtakes_made: int = 0

var race_started: bool = false
var has_finished: bool = false
var finish_time: float = 0.0
var race_clock: float = 0.0
var current_lap_time: float = 0.0
var last_lap_time: float = 0.0
var best_lap_time: float = 0.0

## Oyuncu girişini geçici olarak kapatmak için (ör. sonuç ekranı).
var input_enabled: bool = true

## Otomatik yarış çizgisi (oyuncu, L tuşu): açıkken A/D basılı değilse araç yarış çizgisini
## (RacingLine, Elit genişlik) izler; A/D'ye basınca kontrol anında oyuncuya geçer.
## Gaz/fren zaten otomatik; bu yalnızca direksiyonu doldurur. Statlara / hıza etkisi yoktur.
var auto_line_enabled: bool = false
## Bu tick'te direksiyonu otomatik çizgi mi verdi (otomatik pilot tahmini ve HUD okur).
var auto_line_steering: bool = false
var _line_driver: F1AIDriver = null

## Savrulma (Adım 2): risk / ödül — otomatik yarış çizgisi limitin %94'ünde gider (manuel: CarPhysics.target_margin
## = %97) ve savrulma itkileri CarOversteer.AUTO_LINE_RISK ile küçülür.
const AUTO_LINE_MARGIN: float = 0.94
## Klavye direksiyonu kademeli: tam kırma ~0.13 sn, bırakma ~0.08 sn (kazara sert hareketi yumuşatır).
const KEYBOARD_STEER_RATE: float = 7.5
## Yön modeli: klavye daha yumuşak (direksiyon yanal ivme verdiği için ani basış yolu sert büker).
static var keyboard_rate_heading: float = 8.0
static var keyboard_release_heading: float = 12.0
const KEYBOARD_STEER_RELEASE: float = 12.0
## Yön modeli yumuşak klavye direksiyonu: basma süresiyle orantılı. İlk KEY_SOFT_T0 sn içinde KEY_SOFT_START
## (anında tepki), sonra doğrusal olarak key_soft_full sn sonunda tam kırma. Bırakınca keyboard_release_heading ile söner.
static var keyboard_soft_steer: bool = true
const KEY_SOFT_T0: float = 0.06
const KEY_SOFT_START: float = 0.25
static var key_soft_full: float = 0.40
const KEY_SOFT_FOLLOW_RATE: float = 30.0
## Gamepad: analog çubuk direksiyonu doğrudan verir (basma süresi yumuşatması yok). Ölü bölgeden sonra
## üstel eğri (küçük itiş = ince düzeltme), hedefe bu hızla yaklaşır.
const PAD_STEER_RATE: float = 14.0
const PAD_STEER_EXPONENT: float = 1.25
var _key_dir: float = 0.0
var _key_hold: float = 0.0

## ATAK (W / ↑ basılı): geç fren + erken gaz. Otomatik pilot limitin %102'sine gider (sınırın biraz ötesi), fren zarfını olduğundan
## güçlü varsayar (fren noktası ileri kayar; gerçek fren gücü değişmez → fazla hızla girersen understeer),
## limitte gaz arkayı kaydırabilir (CarOversteer), savrulma riski otomatik çizgide de tam, lastik daha çok aşınır.
const ATTACK_MARGIN: float = 1.02
const ATTACK_BRAKE_ENVELOPE: float = 1.10
const ATTACK_TIRE_WEAR: float = 1.35
## KALKIŞ TEPKİSİ: ışıklar sönünce oyuncu Atak'a basar; araç basınca kalkar. Tepki süresine göre ilk
## LAUNCH_BONUS_TIME saniyede ek ivme: <= LAUNCH_BEST_REACTION → LAUNCH_BONUS_MAX, >= LAUNCH_ZERO_REACTION → 0.
## Hiç basmazsa LAUNCH_AUTO_DELAY sonunda bonussuz kalkar. Işıklar yanarken basarsa erken kalkış: patinaj.
const LAUNCH_AUTO_DELAY: float = 0.6
const LAUNCH_BONUS_TIME: float = 3.0
const LAUNCH_BONUS_MAX: float = 0.15
const LAUNCH_BEST_REACTION: float = 0.15
const LAUNCH_ZERO_REACTION: float = 0.45
const JUMP_START_DELAY: float = 0.8
const JUMP_START_MULT: float = 0.85
## Oyuncunun kalkış tepkisi ölçüldü (tepki sn; erken kalkışta -1). rating: "MÜKEMMEL" / "İYİ" / "ORTA" / "YAVAŞ" /
## "OTOMATİK" / "ERKEN".
signal launch_result(car: F1Car, reaction: float, rating: String)
## Bu tick'te Atak aktif (oyuncu W / ↑ basılı, pistte).
var attack_active: bool = false
## Kalkış tepkisi sistemi açık mı (normal start; kırmızı bayrak yeniden startında kapalı).
var launch_reaction_enabled: bool = true
var launch_reaction: float = -1.0
var launch_rating: String = ""
var _launch_waiting: bool = false
var _launch_t: float = 0.0
var _launch_mult: float = 1.0
var jump_start: bool = false
var _launch_end: float = 0.0
var oversteer: CarOversteer = CarOversteer.new()
var _manual_steer: float = 0.0

## Öğretici: park edilmiş araç pistte yok sayılır (görünmez, fizik çalışmaz) — trafik dersinde açılır.
var tutorial_parked: bool = false

## Ulaşılabilir yol tahmini (CarPhysics): yan yana araçların bıraktığı yanal bant (metre, merkezden; + sağ).
const SIDE_BLOCK_LONG: float = 7.0
const SIDE_BLOCK_LAT: float = 4.5
const SIDE_BLOCK_GAP: float = 2.4
## Manuel oyuncu: aracın bulunduğu noktadan yerel ideal yol (otomatik pilot hızı buna göre seçer).
var local_ideal: LocalIdealPath = null
## true: yerel ideal yol yerine temkinli (direksiyon) tahmini (öğretici gibi özel durumlar için).
var conservative_prediction: bool = false
var side_block_left: float = -INF
var side_block_right: float = INF
## Otomatik pilotun son tahmini yolu (F4 görseli): normalize lat dizisi, başlangıç mesafesi, adım, viraj limitli mi.
var predicted_lats: PackedFloat32Array = PackedFloat32Array()
var predicted_limited: PackedByteArray = PackedByteArray()
var predicted_d0: float = 0.0
var predicted_step: float = 6.0
var predicted_follow_line: bool = false
## Görsel: savrulma açısı iki fizik tick'i arasında interpolasyonla (rad, + = burun sola).
var visual_slip: float = 0.0
var _slip_prev: float = 0.0
var _slip_curr: float = 0.0

# ==============================================================================
# STAT / MODIFIER ALTYAPISI (Aşama 5 kartlar, Aşama 6 parçalar, Aşama 7 pilotlar)
# ==============================================================================
## Aşama 6: PartManager.calculate_car_stats() çıktısı (oyuncu) veya nötr statlar (AI).
var base_stats: Dictionary = {}
## {id, stat_key, multiplier, duration, remaining} — duration <= 0: kalıcı (kaldırılana dek).
var active_modifiers: Array[Dictionary] = []
## Pilot pasifi (Aşama 7 Max Verstappen): fren noktasını geciktirir, viraj hızını hafif korur.
## Parçaların late_braking_bonus'u ve kartlarınki ile toplanır.
var late_braking_bonus: float = 0.0
## AI tempo çarpanı (0.975–1.020). Oyuncu için 1.0.
var pace_multiplier: float = 1.0
## AI viraj becerisi (0.97–1.03) — viraj hızına çok küçük etki.
var cornering_multiplier: float = 1.0
## Yetenek kartı etki motoru (Aşama 5). AI araçlarında null.
var card_manager: CardEffectManager = null

# Kart çarpanları (her karede card_manager'dan okunur; kartsız araçta nötr).
var _card_top_mult: float = 1.0
var _card_corner_mult: float = 1.0
var _card_accel_mult: float = 1.0
var _card_late_braking: float = 0.0
var _card_slip_mult: float = 1.0
var _card_overtake_duration_add: float = 0.0
var _card_cooldown_mult: float = 1.0
var _card_charge_mult: float = 1.0
var _card_drs_power_mult: float = 1.0
var _card_kerb_loss_mult: float = 1.0
var _card_agility_mult: float = 1.0
var _card_contact_loss_mult: float = 1.0
var _card_tire_wear_mult: float = 1.0
var _card_boosting: bool = false
var _overtake_duration_total: float = OVERTAKE_DURATION

# Parça fizik çarpanları (Aşama 6). AI ve parçasız araçta nötr (1.0 / 0.0).
var _part_top_mult: float = 1.0
var _part_accel_mult: float = 1.0
var _part_corner_mult: float = 1.0
var _part_late_braking: float = 0.0
var _part_agility_mult: float = 1.0
var _part_ers_duration_mult: float = 1.0
var _part_ers_power_mult: float = 1.0
var _part_ers_cooldown_mult: float = 1.0
var _part_slip_mult: float = 1.0
var _part_contact_loss_mult: float = 1.0
var _part_tire_wear_mult: float = 1.0
var _part_kerb_loss_mult: float = 1.0

# Pilot özel pasifleri (Aşama 7, yalnızca oyuncu; base_stats içindeki driver_* anahtarlarından).
# Pilotun genel bonusu ve stat eklemeleri zaten _part_* çarpanlarına katılmıştır (çift sayılmaz).
# late_braking_bonus (yukarıda) = pilotun geç frenleme payı: telemetri + viraj çıkışı ivmesi için.
var driver_id: String = ""
var _drv_clean_air_add: float = 0.0
var _drv_slip_mult: float = 1.0
var _drv_overtake_duration_add: float = 0.0
var _drv_cooldown_mult: float = 1.0
var _drv_contact_loss_mult: float = 1.0
var _drv_tire_wear_mult: float = 1.0
var _drv_kerb_loss_mult: float = 1.0
var _drv_launch_mult: float = 1.0
var _drv_launch_time: float = 0.0
var _drv_overtake_boost_pct: float = 0.0
var _overtake_boost_timer: float = 0.0
var _corner_exit_timer: float = 0.0
var _was_braking: bool = false
var _passive_notify_cooldown: float = 0.0

## Pilot özel pasifi tetiklendi ("late_braking", "overtake_boost", "start_launch", "clean_air").
signal driver_passive_triggered(car: F1Car, passive_id: String)

# ==============================================================================
# GP LASTİK & PİT STOP (Aşama 12 — yalnızca Gerçek GP modunda etkin)
# ==============================================================================
## Pit durum makinesi. Pit penceresi start/finish çizgisini geçer: araç pit yolundayken de
## distance_on_track / total_distance normal ilerler, tur sayımı _advance içinde kesintisizdir.
enum PitState { ON_TRACK, ENTERING_PIT, IN_PIT_LANE, IN_PIT_BOX, EXITING_PIT }

signal pit_entry_started(car: F1Car)
signal pit_box_started(car: F1Car, duration: float, new_compound: int)
signal pit_stop_completed(car: F1Car, new_compound: int, duration: float)
signal pit_exit_completed(car: F1Car)

const PIT_LANE_SPEED: float = 22.22            # 80 km/s
const PIT_BLEND_DISTANCE: float = 60.0         # giriş / çıkış şeridi geçiş mesafesi (m)
const PIT_BOX_DECEL: float = 14.0
const PIT_EXIT_LATERAL: float = 0.65
const KERB_WEAR_FACTOR: float = 1.25

var tire_wear_enabled: bool = false
var tire_compound: int = GameConstants.TireCompound.MEDIUM
var tire_health: float = 100.0
var tire_age_laps: int = 0
var compounds_used: Array[int] = []
var pit_stops_made: int = 0
var pit_state: int = PitState.ON_TRACK
var pit_requested: bool = false
var next_pit_compound: int = GameConstants.TireCompound.HARD
var pit_box_timer: float = 0.0
var pit_box_duration: float = 2.6
var pit_blend: float = 0.0
var pit_box_distance: float = 0.0
var pit_stopped_this_pass: bool = false
## Son pit kutusu süresi (HUD "PİT TAMAMLANDI (2.41 sn)").
var last_pit_duration: float = 0.0
## Kullanılan hamur sırası (sonuç ekranı "M → H").
var compound_history: Array[int] = []

# ==============================================================================
# BAYRAKLAR / KAZALAR (Aşama 13 — yalnızca Gerçek GP)
# ==============================================================================
signal car_retired(car: F1Car, reason: String)

## Güvenlik Aracı konvoyu: hedef konuma göre en fazla bu kadar hızlanarak yetişir (m/s).
const SC_CATCHUP_SPEED: float = 26.0
const RETIRE_DECEL: float = 18.0

var is_retired: bool = false
var retire_reason: String = ""
## Bayrak hız sınırı (efektif azami hızın oranı). 1.0 = sınırsız.
var flag_speed_cap_mult: float = 1.0
var overtaking_allowed: bool = true
var drs_allowed: bool = true
## Güvenlik Aracı arkasındaki hedef pist konumu (-1 = kapalı) ve Güvenlik Aracı hızı.
var safety_car_target_dist: float = -1.0
var safety_car_speed: float = 0.0
## Kırmızı bayrak sonrası tamamlanan tur, en hızlı tur hesabına girmez.
var _lap_time_invalid: bool = false

var _vip_pit_bonus: float = 0.0
var _pit_box_local: float = 0.0
var _tire_base_life: float = 26.0
var _tire_spec_top: float = 1.0
var _tire_spec_corner: float = 1.0
var _tire_spec_accel: float = 1.0
var _tire_top_mult: float = 1.0
var _tire_corner_mult: float = 1.0
var _tire_accel_mult: float = 1.0
var _tire_brake_mult: float = 1.0

var visual: F1CarVisual = null
var spline: TrackSpline = null
var track_data: Dictionary = {}

var _calibration: Dictionary = {}
var _corner_speeds: PackedFloat32Array = PackedFloat32Array()
var _relative_order: Dictionary = {}
var _timing: PackedFloat32Array = PackedFloat32Array()
var _block_speed: float = INF
var _start_delay: float = 0.0
var _contact_timer: float = 0.0
var _usable_half_width: float = 7.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# ==============================================================================
# TURN-PHYSICS DURUMU
# ==============================================================================
## Paylaşılan fizik ayarları (CarPhysics.get_shared()).
var physics: CarPhysics = null
## Tek kontrol girdisi katmanı: throttle / brake / steer (+ oyuncu "Yavaşla").
var controls: CarControls = CarControls.new()
## Understeer dışa kayma hızı (m/sn, sağ = +). lateral_velocity (direksiyon) ile toplanır.
var slide_velocity: float = 0.0
## Aracın şu an çizdiği yayın işaretli eğriliği (1/m, sola = +), yumuşatılmış.
var path_curvature: float = 0.0
## Yön modeli: aracın GERÇEK hareketinden yol eğriliği (1/m, + sola) — lastik / understeer / savrulma bunu kullanır.
var actual_curvature: float = 0.0
## Şu anki yay için limit hız (m/sn, düzlükte INF) ve otomatik pilotun hedef hızı.
var corner_limit_speed: float = INF
var auto_target_speed: float = 0.0
## Bu tick'te lastiğin taşıyamadığı yanal ivme (m/sn², 0 = kayma yok).
var understeer_excess: float = 0.0
var surface: int = CarPhysics.Surface.ASPHALT
var is_on_grass: bool = false
var is_at_track_limit: bool = false
## Pist dışına çıkış kayıtları: {"lap", "distance", "race_time", "side"} (ileride ceza sistemi).
var track_limit_events: Array[Dictionary] = []
var _rumble_intensity: float = 0.0

# ==============================================================================
# GÖVDE DURUŞU (Adım 1, yalnızca görsel — fiziği / tur sürelerini etkilemez)
# ==============================================================================
## Virajda burun hareket yönünün biraz içine bakar (lastik kayma açısı, limitte ~3.5°);
## understeer'de burun içe bakarken araç dışa kayar; kerb / çimde hafif yalpalama.
const ATTITUDE_CORNER_YAW: float = 0.08         # rad (~4.6°), yanal ivme ATTITUDE_REF_ACCEL iken
const ATTITUDE_REF_ACCEL: float = 40.0          # m/sn² (~4 g, F1 viraj limiti mertebesi)
const ATTITUDE_UNDERSTEER_YAW: float = 0.10     # rad, understeer fazlası ATTITUDE_UNDERSTEER_REF iken
const ATTITUDE_UNDERSTEER_REF: float = 8.0      # m/sn²
const ATTITUDE_KERB_WOBBLE: float = 0.012       # rad
const ATTITUDE_GRASS_WOBBLE: float = 0.035      # rad
const ATTITUDE_MAX_YAW: float = 0.16            # rad (~9°) — Adım 2 savrulma bunu aşacak
const ATTITUDE_RESPONSE: float = 6.0            # 1/sn yumuşatma
## Gövdenin hareket yönüne göre ek dönüşü (rad, + = burun sola) ve yumuşatılmış normalize yanal ivme
## (-1..1, + = sola dönüş). Kamera ikisini de okur.
var visual_attitude_yaw: float = 0.0
var visual_lateral_g: float = 0.0
var _attitude_time: float = 0.0

var _target_tick: int = 0
var _cached_physics_target: float = -1.0

# Yatay sürtünme (scrub) — her pist üstü tick'te _update_on_track başında hesaplanır.
## Ölçülen gerçek yatay hız (m/sn, understeer kayması hariç).
var scrub_lateral_speed: float = 0.0
## Bu tick'teki sürtünme ivmesi (m/sn², k · v_yatay²).
var scrub_decel: float = 0.0
## Otomatik gazın bu tick'te hedeflediği geçici tavan (m/sn).
var scrub_speed_cap: float = INF
var _physics_tick: int = 0
var _scrub_prev_tick: int = -10
var _scrub_prev_lat: float = 0.0
var _scrub_prev_slide: float = 0.0
var _scrub_debug_overlay: Node = null

# Görsel interpolasyon (fizik 60 Hz, ekran daha sık olabilir).
## Kameranın kullandığı, iki fizik tick'i arasında interpolasyonlu pist mesafesi / yatay konum.
var visual_distance: float = 0.0
var visual_lateral: float = 0.0
var _xf_prev: Transform3D = Transform3D.IDENTITY
var _xf_curr: Transform3D = Transform3D.IDENTITY
var _vis_dist_prev: float = 0.0
var _vis_dist_curr: float = 0.0
var _vis_lat_prev: float = 0.0
var _vis_lat_curr: float = 0.0

# --- ONLINE (NetSession) ---
## true: bu araç başka bir makinede simüle edilir; burada yalnızca ağdan gelen durumlar çizilir.
var net_proxy: bool = false
## Online insan oyuncunun peer kimliği (AI ve yerel oyuncu: 0 / kendi id).
var net_peer_id: int = 0
## Alınan durumlar: [alış_zamanı, total_distance, lateral, speed, slip, steer, flags, lap, finish_time, best, last, lat_vel]
var _net_buffer: Array = []
## Proxy yarış saati için son net_proxy_step zamanı (liderle fark hesabı _timing okur).
var _net_last_step: float = -1.0
## Interpolasyon gecikmesi (sn): ~3 durum paketi (30 Hz) tampon → titremesiz hareket.
const NET_INTERP_DELAY: float = 0.1
## Paket gelmezse en fazla bu kadar ileri tahmin (sn).
const NET_MAX_EXTRAPOLATE: float = 0.25
## Bu süreden uzun paket gelmezse (donan / takılan oyuncu) araç "hayalet" olur: kimseyi engellemez.
const NET_STALE_TIME: float = 1.0
var net_stale: bool = false
const NET_FLAG_BRAKING: int = 1
const NET_FLAG_OVERTAKE: int = 2
const NET_FLAG_FINISHED: int = 4
const NET_FLAG_KERB: int = 8
const NET_FLAG_STARTED: int = 16
const NET_FLAG_RETIRED: int = 32


func _init() -> void:
	_rng.randomize()
	physics = CarPhysics.get_shared()
	visual = F1CarVisual.new()
	visual.name = "Visual"
	add_child(visual)


# ==============================================================================
# KURULUM
# ==============================================================================
func setup(track_spline: TrackSpline, data: Dictionary, player_controlled: bool) -> void:
	spline = track_spline
	track_data = data
	is_player = player_controlled
	_calibration = get_track_calibration(spline, data)
	_corner_speeds = _calibration["corner_speeds"]
	_usable_half_width = maxf(spline.get_half_width() - TrackSpline.CAR_TRACK_MARGIN, 0.5)
	# Oyuncu: 6 parça + aktif pilot (genel bonus + özel pasif, ustalık dahil) + VIP — tek sözlük.
	# AI: nötr orta sıra referans aracı (pist kalibrasyonu bunu hedefler).
	if is_player:
		base_stats = GameState.calculate_base_car_stats()
	elif base_stats.is_empty():
		base_stats = PartManager.get_neutral_car_stats()
	_refresh_stat_multipliers()
	# Görsel paket: oyuncu aracında parça seviyesine göre aero detayları + titanyum kıvılcımları; AI'da kıvılcım kapalı (22 araç FPS).
	if is_player:
		visual.apply_part_visual_tiers(GameState.equipped_parts)
	visual.set_sparks_enabled(is_player)
	# Yatay sürtünme debug göstergesi (CarPhysics.debug_scrub_overlay ile kapatılır).
	if is_player and physics.debug_scrub_overlay and _scrub_debug_overlay == null:
		_scrub_debug_overlay = ScrubDebugOverlay.new(self)
		add_child(_scrub_debug_overlay)
	_update_transform()


## base_stats içindeki driver_* anahtarlarından pilot özel pasiflerini yükler (eksikse nötr).
## Gerçekçi F1 sınırları içinde kırpılır.
func _apply_driver_passives() -> void:
	driver_id = String(base_stats.get("driver_id", ""))
	late_braking_bonus = clampf(float(base_stats.get("driver_late_braking_bonus", 0.0)), 0.0, 0.35)
	_drv_clean_air_add = clampf(float(base_stats.get("driver_clean_air_add", 0.0)), 0.0, 0.025)
	_drv_slip_mult = 1.0 + clampf(float(base_stats.get("driver_slipstream_mult_add", 0.0)), 0.0, 0.30)
	_drv_overtake_duration_add = clampf(float(base_stats.get("driver_overtake_duration_add", 0.0)), 0.0, 1.0)
	_drv_cooldown_mult = clampf(float(base_stats.get("driver_overtake_cooldown_mult", 1.0)), 0.75, 1.0)
	_drv_contact_loss_mult = clampf(float(base_stats.get("driver_contact_loss_mult", 1.0)), 0.40, 1.0)
	_drv_tire_wear_mult = clampf(float(base_stats.get("driver_tire_wear_mult", 1.0)), 0.70, 1.0)
	_drv_kerb_loss_mult = clampf(float(base_stats.get("driver_kerb_loss_mult", 1.0)), 0.50, 1.0)
	_drv_launch_mult = clampf(float(base_stats.get("driver_start_launch_mult", 1.0)), 1.0, 1.10)
	_drv_launch_time = DriverDatabase.START_LAUNCH_TIME if _drv_launch_mult > 1.0 else 0.0
	_drv_overtake_boost_pct = clampf(float(base_stats.get("driver_on_overtake_boost_pct", 0.0)), 0.0, 0.06)


## Start kalkışı (Antonelli / Hülkenberg / Stroll / Lindblad): yarışın ilk saniyelerinde ek ivme.
func _get_launch_mult() -> float:
	var mult: float = 1.0
	if _drv_launch_time > 0.0 and race_clock < _drv_launch_time:
		mult = _drv_launch_mult
	# Oyuncu kalkış tepkisi bonusu (ya da erken kalkış patinajı).
	if _launch_mult != 1.0 and race_clock < _launch_end:
		mult *= _launch_mult
	return mult


## Kalkış tepkisi: ışıklar söndükten sonra Atak'a basılana kadar bekler; basınca tepki süresine göre bonus.
func _update_launch(dt: float) -> void:
	_launch_t += dt
	var pressed: bool = input_enabled and InputMap.has_action("attack") and Input.is_action_pressed("attack")
	if pressed:
		_launch_waiting = false
		_start_delay = 0.0
		launch_reaction = _launch_t
		var q: float = clampf((_launch_t - LAUNCH_BEST_REACTION) / (LAUNCH_ZERO_REACTION - LAUNCH_BEST_REACTION), 0.0, 1.0)
		_launch_mult = 1.0 + LAUNCH_BONUS_MAX * (1.0 - q)
		_launch_end = race_clock + LAUNCH_BONUS_TIME
		if _launch_t <= 0.20:
			launch_rating = "MÜKEMMEL"
		elif _launch_t <= 0.30:
			launch_rating = "İYİ"
		elif _launch_t <= LAUNCH_ZERO_REACTION:
			launch_rating = "ORTA"
		else:
			launch_rating = "YAVAŞ"
		launch_result.emit(self, launch_reaction, launch_rating)
	elif _launch_t >= LAUNCH_AUTO_DELAY:
		_launch_waiting = false
		_start_delay = 0.0
		launch_rating = "OTOMATİK"
		launch_result.emit(self, -1.0, launch_rating)


## Atak'ta otomatik pilot fren zarfını olduğundan güçlü varsayar (daha geç fren noktası).
func get_attack_brake_mult() -> float:
	return ATTACK_BRAKE_ENVELOPE if attack_active else 1.0


## Hamilton "Lastik Fısıldayan": önünde 25 m içinde araç yokken temiz hava temposu (düzlük + viraj).
func _get_clean_air_mult() -> float:
	if _drv_clean_air_add > 0.0 and is_clean_air and race_started:
		return 1.0 + _drv_clean_air_add
	return 1.0


## Pilot ivme pasifleri: geç frenleme sonrası viraj çıkışı + sollama sonrası (Piastri) + start.
func _get_driver_accel_mult() -> float:
	var mult: float = _get_launch_mult()
	if _corner_exit_timer > 0.0:
		mult *= 1.0 + late_braking_bonus * CORNER_EXIT_ACCEL_FACTOR + _card_late_braking * CARD_EXIT_ACCEL_FACTOR
	if _overtake_boost_timer > 0.0:
		mult *= 1.0 + _drv_overtake_boost_pct
	return mult


func _notify_driver_passive(passive_id: String) -> void:
	if not is_player or _passive_notify_cooldown > 0.0:
		return
	_passive_notify_cooldown = DRIVER_PASSIVE_NOTIFY_INTERVAL
	driver_passive_triggered.emit(self, passive_id)


func configure_identity(id: String, full_name: String, short_code: String, team: String, primary: Color, secondary: Color, helmet: Color) -> void:
	car_id = id
	# Savrulma RNG: kimliğe bağlı, deterministik (aynı grid → aynı yarış).
	oversteer = CarOversteer.new(hash(id) + 7919)
	driver_name = full_name
	short_name = short_code
	team_name = team
	team_color = primary
	name = "Car_%s" % short_code
	visual.set_livery(primary, secondary, helmet)


func set_base_stats(stats: Dictionary) -> void:
	base_stats = stats.duplicate(true)
	_refresh_stat_multipliers()


func set_ai_driver(driver: F1AIDriver) -> void:
	ai_driver = driver
	if driver != null:
		pace_multiplier = driver.skill_pace
		cornering_multiplier = driver.cornering_skill


## Otomatik yarış çizgisini açar / kapatır (oyuncu aracı). Sürücü tempo / statlara dokunmaz.
func set_auto_line(enabled: bool) -> void:
	auto_line_enabled = enabled
	if enabled and _line_driver == null:
		# Elit beceri = çizginin tamamı; sollama / savunma yok (follow_line_only).
		_line_driver = F1AIDriver.new(1.0, 1.0, 0.25, 0.2, 0.0, 7, 1.0)
		_line_driver.follow_line_only = true
	if not enabled:
		auto_line_steering = false


## Otomatik pilotun ileri tahmininde kullanılacak direksiyon planı: AI kendi planı,
## oyuncu yalnızca otomatik yarış çizgisi direksiyonu verirken; aksi halde null (direksiyon tahmini).
func get_steering_plan() -> F1AIDriver:
	if not is_player:
		return ai_driver if ai_driver != null and ai_driver.has_plan() else null
	if auto_line_steering and _line_driver != null and _line_driver.has_plan():
		return _line_driver
	return null


## Aracı start çizgisinin gerisindeki grid cebine, hızı 0 olacak şekilde yerleştirir.
func set_grid_start(start_distance: float, start_lateral: float) -> void:
	place_at(start_distance, start_lateral, 0.0)
	race_started = false


## Aracı verilen konuma ve hıza yerleştirir (test sürüşü / yeniden başlatma).
func place_at(start_distance: float, start_lateral: float, speed: float) -> void:
	total_distance = start_distance
	distance_on_track = spline.wrap_distance(start_distance) if spline != null else start_distance
	lateral_pos = clampf(start_lateral, -1.0, 1.0)
	lateral_velocity = 0.0
	_reset_turn_physics()
	track_limit_events.clear()
	current_speed = maxf(speed, 0.0)
	current_lap = 1
	current_lap_time = 0.0
	last_lap_time = 0.0
	best_lap_time = 0.0
	race_clock = 0.0
	has_finished = false
	finish_time = 0.0
	overtake_charge = 0.0
	is_overtake_mode = false
	overtake_timer = 0.0
	overtake_cooldown = 0.0
	overtakes_made = 0
	is_blocked = false
	is_in_slipstream = false
	is_clean_air = true
	is_close_following = false
	_overtake_duration_total = OVERTAKE_DURATION
	pit_state = PitState.ON_TRACK
	pit_blend = 0.0
	pit_requested = false
	_overtake_boost_timer = 0.0
	_corner_exit_timer = 0.0
	_was_braking = false
	_passive_notify_cooldown = 0.0
	_relative_order.clear()
	_timing = PackedFloat32Array()
	_update_transform()


## Işıklar söndü: araç kalkar. AI'da gerçekçi küçük tepki süresi farkı (0.05–0.22 sn).
func start_race(reaction_delay: float = -1.0) -> void:
	race_started = true
	race_clock = 0.0
	current_lap_time = 0.0
	if reaction_delay >= 0.0:
		_start_delay = reaction_delay
	elif is_player and launch_reaction_enabled:
		# Kalkış tepkisi: araç oyuncu Atak'a basınca kalkar (en geç LAUNCH_AUTO_DELAY sonra, bonussuz).
		_launch_mult = 1.0
		launch_reaction = -1.0
		if jump_start:
			_start_delay = JUMP_START_DELAY
			_launch_mult = JUMP_START_MULT
			_launch_end = JUMP_START_DELAY + LAUNCH_BONUS_TIME
			launch_rating = "ERKEN"
			launch_result.emit(self, -1.0, launch_rating)
		else:
			_launch_waiting = true
			_launch_t = 0.0
			_start_delay = LAUNCH_AUTO_DELAY
	elif is_player:
		_start_delay = 0.08
	else:
		_start_delay = _rng.randf_range(0.05, 0.22)
	if _drv_launch_mult > 1.0:
		_notify_driver_passive("start_launch")


## Yarışı bitiren araç soğuma turu temposunda pistte akmaya devam eder (AI kontrolünde).
func mark_finished(race_elapsed_time: float) -> void:
	if has_finished:
		return
	has_finished = true
	finish_time = race_elapsed_time
	is_overtake_mode = false
	overtake_timer = 0.0


# ==============================================================================
# ONLINE — durum paketleme / proxy çizimi
# ==============================================================================
## Bu aracın ağ durumu (gönderen tarafta, fizik tick'inden sonra).
func net_pack_state() -> Array:
	var flags: int = 0
	if is_braking: flags |= NET_FLAG_BRAKING
	if is_overtake_mode: flags |= NET_FLAG_OVERTAKE
	if has_finished: flags |= NET_FLAG_FINISHED
	if is_on_kerb: flags |= NET_FLAG_KERB
	if race_started: flags |= NET_FLAG_STARTED
	if is_retired: flags |= NET_FLAG_RETIRED
	return [car_id, total_distance, lateral_pos, current_speed, oversteer.slip, steer_input, flags,
		current_lap, finish_time, best_lap_time, last_lap_time, get_total_lateral_velocity()]


## Donan oyuncunun aracı yarı saydam (hayalet) görünür.
func _net_set_ghost_look(node: Node, amount: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = amount
	for child: Node in node.get_children():
		_net_set_ghost_look(child, amount)


## Ağdan gelen durum (alıcı tarafta). Bozuk / eksik paketler yok sayılır.
func net_push_state(state: Array, receive_time: float) -> void:
	if state.size() < 12:
		return
	var entry: Array = [receive_time]
	for i: int in range(1, 12):
		var value: Variant = state[i]
		if not (value is float or value is int):
			return
		entry.append(float(value))
	_net_buffer.append(entry)
	while _net_buffer.size() > 24:
		_net_buffer.pop_front()


## Proxy fizik adımı: tampondan (şimdi − gecikme) anındaki durumu interpolasyonla uygular.
func net_proxy_step(now: float) -> void:
	if spline == null:
		return
	if _net_buffer.is_empty():
		net_stale = true
		return
	var was_stale: bool = net_stale
	net_stale = now - float(_net_buffer[_net_buffer.size() - 1][0]) > NET_STALE_TIME
	if was_stale != net_stale and visual != null:
		_net_set_ghost_look(visual, 0.6 if net_stale else 0.0)
	var render_time: float = now - NET_INTERP_DELAY
	var a: Array = _net_buffer[0]
	var b: Array = a
	for i: int in range(_net_buffer.size() - 1, -1, -1):
		if float(_net_buffer[i][0]) <= render_time:
			a = _net_buffer[i]
			b = _net_buffer[i + 1] if i + 1 < _net_buffer.size() else a
			break
	var total: float
	var lat: float
	if b != a:
		var span: float = maxf(float(b[0]) - float(a[0]), 0.0001)
		var w: float = clampf((render_time - float(a[0])) / span, 0.0, 1.0)
		total = lerpf(float(a[1]), float(b[1]), w)
		lat = lerpf(float(a[2]), float(b[2]), w)
		current_speed = lerpf(float(a[3]), float(b[3]), w)
		oversteer.slip = lerp_angle(float(a[4]), float(b[4]), w)
		steer_input = lerpf(float(a[5]), float(b[5]), w)
	else:
		# Son paketten sonrası: hızla kısa süre ileri tahmin.
		var ahead: float = clampf(render_time - float(a[0]), 0.0, NET_MAX_EXTRAPOLATE)
		total = float(a[1]) + float(a[3]) * ahead
		lat = float(a[2])
		current_speed = float(a[3])
		oversteer.slip = float(a[4])
		steer_input = float(a[5])
	var flags: int = int(b[6])
	total_distance = total
	distance_on_track = spline.wrap_distance(total)
	lateral_pos = lat
	lateral_velocity = float(b[11])
	slide_velocity = 0.0
	is_braking = (flags & NET_FLAG_BRAKING) != 0
	is_overtake_mode = (flags & NET_FLAG_OVERTAKE) != 0
	is_on_kerb = (flags & NET_FLAG_KERB) != 0
	race_started = (flags & NET_FLAG_STARTED) != 0
	if (flags & NET_FLAG_RETIRED) != 0:
		is_retired = true
	# Proxy kendi yarış saatini ve mesafe→zaman örneklerini tutar (sıralamadaki "+x.x" farkları).
	if race_started and not has_finished and _net_last_step >= 0.0:
		race_clock += maxf(now - _net_last_step, 0.0)
	_net_last_step = now
	if race_started:
		_record_timing()
	current_lap = int(b[7])
	best_lap_time = float(b[9])
	last_lap_time = float(b[10])
	if (flags & NET_FLAG_FINISHED) != 0 and not has_finished:
		has_finished = true
		finish_time = float(b[8])
	# Eski paketleri at (render zamanından önceki birini tut).
	while _net_buffer.size() > 2 and float(_net_buffer[1][0]) <= render_time:
		_net_buffer.pop_front()
	_update_transform(false)


# ==============================================================================
# MODIFIER API (manuel tuş yok — kartlar/pilotlar/parçalar çağırır)
# ==============================================================================
func add_modifier(id: String, stat_key: String, multiplier: float, duration: float) -> void:
	for modifier: Dictionary in active_modifiers:
		if String(modifier["id"]) == id:
			modifier["stat_key"] = stat_key
			modifier["multiplier"] = multiplier
			modifier["duration"] = duration
			modifier["remaining"] = duration
			return
	active_modifiers.append({
		"id": id,
		"stat_key": stat_key,
		"multiplier": multiplier,
		"duration": duration,
		"remaining": duration,
	})


func remove_modifier(id: String) -> void:
	for i: int in range(active_modifiers.size() - 1, -1, -1):
		if String(active_modifiers[i]["id"]) == id:
			active_modifiers.remove_at(i)


func clear_modifiers() -> void:
	active_modifiers.clear()


func has_modifier(id: String) -> bool:
	for modifier: Dictionary in active_modifiers:
		if String(modifier["id"]) == id:
			return true
	return false


func get_modifier_multiplier(stat_key: String) -> float:
	var result: float = 1.0
	for modifier: Dictionary in active_modifiers:
		if String(modifier["stat_key"]) == stat_key:
			result *= float(modifier["multiplier"])
	return result


## Süreli bir hız/ivme kartı aktif mi (görsel ERS vurgusu için).
func is_card_boosting() -> bool:
	if _card_boosting:
		return true
	for modifier: Dictionary in active_modifiers:
		var key: String = String(modifier["stat_key"])
		if float(modifier["duration"]) > 0.0 and float(modifier["multiplier"]) > 1.0 and (key == "top_speed" or key == "acceleration"):
			return true
	return false


# ==============================================================================
# YETENEK KARTLARI (Aşama 5)
# ==============================================================================
func set_card_manager(manager: CardEffectManager) -> void:
	card_manager = manager
	refresh_card_multipliers()


## Kart çarpanlarını hemen yeniden okur (kart seçildiğinde / buff tetiklendiğinde).
func refresh_card_multipliers() -> void:
	if card_manager == null:
		_apply_card_multipliers(CardEffectManager.NEUTRAL_MULTIPLIERS)
	else:
		_apply_card_multipliers(card_manager.get_combined_multipliers(is_clean_air, is_close_following))


## O anki kart çarpanları (HUD / hata ayıklama için).
func get_card_multipliers() -> Dictionary:
	return {
		"top_speed_mult": _card_top_mult,
		"corner_speed_mult": _card_corner_mult,
		"accel_mult": _card_accel_mult,
		"late_braking_bonus": _card_late_braking,
		"slipstream_mult": _card_slip_mult,
		"overtake_duration_add": _card_overtake_duration_add,
		"overtake_cooldown_mult": _card_cooldown_mult,
		"overtake_charge_mult": _card_charge_mult,
		"overtake_power_mult": _card_drs_power_mult,
		"kerb_loss_mult": _card_kerb_loss_mult,
		"lateral_agility_mult": _card_agility_mult,
		"contact_loss_mult": _card_contact_loss_mult,
		"tire_wear_mult": _card_tire_wear_mult,
		"is_card_boosting": _card_boosting,
	}


## Lastik aşınma çarpanı = Teker parçası × Lastik Yönetimi kartı (Aşama 12 GP lastikleri okuyacak).
func get_tire_wear_multiplier() -> float:
	return _part_tire_wear_mult * _card_tire_wear_mult * _drv_tire_wear_mult


func _apply_card_multipliers(multipliers: Dictionary) -> void:
	_card_top_mult = clampf(float(multipliers.get("top_speed_mult", 1.0)), 1.0, CardEffectManager.MAX_TOP_SPEED_MULT)
	_card_corner_mult = clampf(float(multipliers.get("corner_speed_mult", 1.0)), 1.0, CardEffectManager.MAX_CORNER_SPEED_MULT)
	_card_accel_mult = clampf(float(multipliers.get("accel_mult", 1.0)), 1.0, CardEffectManager.MAX_ACCEL_MULT)
	_card_late_braking = clampf(float(multipliers.get("late_braking_bonus", 0.0)), 0.0, CardEffectManager.MAX_LATE_BRAKING)
	_card_slip_mult = clampf(float(multipliers.get("slipstream_mult", 1.0)), 1.0, CardEffectManager.MAX_SLIPSTREAM_MULT)
	_card_overtake_duration_add = clampf(float(multipliers.get("overtake_duration_add", 0.0)), 0.0, CardEffectManager.MAX_OVERTAKE_DURATION_ADD)
	_card_cooldown_mult = clampf(float(multipliers.get("overtake_cooldown_mult", 1.0)), CardEffectManager.MIN_OVERTAKE_COOLDOWN_MULT, 1.0)
	_card_charge_mult = clampf(float(multipliers.get("overtake_charge_mult", 1.0)), 1.0, CardEffectManager.MAX_OVERTAKE_CHARGE_MULT)
	_card_drs_power_mult = clampf(float(multipliers.get("overtake_power_mult", 1.0)), 1.0, CardEffectManager.MAX_DRS_POWER_MULT)
	_card_kerb_loss_mult = clampf(float(multipliers.get("kerb_loss_mult", 1.0)), CardEffectManager.MIN_KERB_LOSS_MULT, 1.0)
	_card_agility_mult = clampf(float(multipliers.get("lateral_agility_mult", 1.0)), 1.0, CardEffectManager.MAX_LATERAL_AGILITY_MULT)
	_card_contact_loss_mult = clampf(float(multipliers.get("contact_loss_mult", 1.0)), CardEffectManager.MIN_CONTACT_LOSS_MULT, 1.0)
	_card_tire_wear_mult = clampf(float(multipliers.get("tire_wear_mult", 1.0)), CardEffectManager.MIN_TIRE_WEAR_MULT, 1.0)
	_card_boosting = bool(multipliers.get("is_card_boosting", false))


# ==============================================================================
# SORGULAR
# ==============================================================================
func get_speed_kmh() -> float:
	return current_speed * 3.6


func get_usable_half_width() -> float:
	return _usable_half_width


func get_lateral_meters() -> float:
	return lateral_pos * _usable_half_width


## Bu aracın, kendi statları ve aktif etkileriyle o anki azami hızı (m/sn).
func get_effective_top_speed() -> float:
	var top: float = float(_calibration.get("top_speed", BASE_TOP_SPEED_KMH / 3.6))
	top *= _part_top_mult * _tire_top_mult * _get_clean_air_mult() * pace_multiplier * get_modifier_multiplier("top_speed")
	var bonus: float = 0.0
	if is_in_slipstream:
		bonus += SLIP_TOP_BONUS * slipstream_intensity * _card_slip_mult * _part_slip_mult * _drv_slip_mult
	if is_overtake_mode:
		bonus += OVERTAKE_TOP_BONUS * _part_ers_power_mult * get_modifier_multiplier("ers_power") * _card_drs_power_mult
	# Kart + hava koridoru + DRS toplamı (güvenlik tavanı MAX_DYNAMIC_SPEED_MULT), sonra yumuşak sınır:
	# 360 km/s'ye kadar tam etkili, üstünde hava direnci gibi azalan getiri (soft_speed_cap).
	var dynamic_mult: float = minf(_card_top_mult * (1.0 + bonus), MAX_DYNAMIC_SPEED_MULT)
	top = soft_speed_cap(top * dynamic_mult)
	if is_on_kerb:
		top *= 1.0 - (1.0 - KERB_SPEED_FACTOR) * _card_kerb_loss_mult * _part_kerb_loss_mult * _drv_kerb_loss_mult
	return top


## Pistin bu araç için kalibre edilmiş referans azami hızı (bonuslar hariç, km/s).
func get_reference_top_speed_kmh() -> float:
	return float(_calibration.get("top_speed", BASE_TOP_SPEED_KMH / 3.6)) * _part_top_mult * pace_multiplier * 3.6


func get_overtake_bar_value() -> float:
	if is_overtake_mode:
		return clampf(overtake_timer / maxf(_overtake_duration_total, 0.01), 0.0, 1.0)
	return overtake_charge


## Yarışta kat edilen mesafeye ulaştığı yarış saati (canlı fark hesabı). Ulaşmadıysa -1.
func get_time_at_distance(race_distance: float) -> float:
	var f: float = (race_distance + TIMING_OFFSET) / TIMING_SPACING
	if f < 0.0:
		return -1.0
	var index: int = int(floor(f))
	if index + 1 < _timing.size():
		return lerpf(_timing[index], _timing[index + 1], f - float(index))
	if index < _timing.size():
		return _timing[index]
	return -1.0


# ==============================================================================
# KARE GÜNCELLEMESİ
# ==============================================================================
func physics_step(delta: float, all_cars: Array[F1Car]) -> void:
	if spline == null or tutorial_parked:
		return
	var dt: float = minf(delta, 0.05)
	_physics_tick += 1
	# Kart etkileri: süreli buff'lar aynı sınırlandırılmış dt ile ilerler (duraklatma sonrası sıçrama yok).
	if card_manager != null:
		card_manager.update(dt)
		_apply_card_multipliers(card_manager.get_combined_multipliers(is_clean_air, is_close_following))
	_update_modifiers(dt)
	if _overtake_boost_timer > 0.0:
		_overtake_boost_timer -= dt
	if _corner_exit_timer > 0.0:
		_corner_exit_timer -= dt
	if _passive_notify_cooldown > 0.0:
		_passive_notify_cooldown -= dt
	_update_overtake_state(dt)
	if _contact_timer > 0.0:
		_contact_timer -= dt
	is_in_contact = _contact_timer > 0.0

	# Direksiyon: oyuncu girişi veya AI komutu (pit yolunda direksiyon kilitli).
	var steer: float = 0.0
	auto_line_steering = false
	# Yön modeli: "yanal hızı koru" yalnızca AI / oto çizgi direksiyonu bu tick isterse açık.
	controls.hold_lateral = false
	if is_out_of_play():
		steer = 0.0
		_manual_steer = 0.0
	elif is_player and not has_finished and input_enabled:
		var axis: float = Input.get_axis("move_left", "move_right")
		# Klavye: hedefe kademeli yaklaş (yön değiştirirken ve bırakırken hızlı, basarken ~0.13 sn).
		var press_rate: float = keyboard_rate_heading if physics.heading_model else KEYBOARD_STEER_RATE
		var release_rate: float = keyboard_release_heading if physics.heading_model else KEYBOARD_STEER_RELEASE
		var steer_target: float = axis
		var pad_steer: bool = PadInput.using_gamepad
		if pad_steer:
			steer_target = signf(axis) * pow(absf(axis), PAD_STEER_EXPONENT)
			press_rate = PAD_STEER_RATE
			release_rate = PAD_STEER_RATE
			_key_dir = 0.0
			_key_hold = 0.0
		elif physics.heading_model and keyboard_soft_steer:
			# Yumuşak dönüş: direksiyon tuşa basma süresiyle orantılı (kısa basış = küçük düzeltme, uzun = tam).
			if absf(axis) > 0.05:
				if signf(axis) != _key_dir:
					_key_dir = signf(axis)
					_key_hold = 0.0
				_key_hold += dt
				steer_target = _key_dir * keyboard_soft_curve(_key_hold) * absf(axis)
			else:
				_key_dir = 0.0
				_key_hold = 0.0
			press_rate = KEY_SOFT_FOLLOW_RATE
		var rate: float = release_rate if absf(steer_target) < absf(_manual_steer) or signf(steer_target) != signf(_manual_steer) else press_rate
		_manual_steer = move_toward(_manual_steer, steer_target, rate * dt)
		steer = _manual_steer
		# Otomatik yarış çizgisi: A/D basılı değilken direksiyonu çizgi sürücüsü verir.
		if auto_line_enabled and _line_driver != null and absf(axis) < 0.05:
			steer = _line_driver.compute_steer_input(self, all_cars, spline, dt)
			auto_line_steering = true
			_manual_steer = 0.0
	elif ai_driver != null:
		steer = ai_driver.compute_steer_input(self, all_cars, spline, dt)
	# Tam spin sırasında direksiyon etkisiz.
	if oversteer.is_spinning:
		steer = 0.0
	steer_input = clampf(steer, -1.0, 1.0)
	# turn-physics: tek kontrol girdisi katmanı. Gaz/fren aşağıda otomatik pilottan dolar.
	controls.steer = steer_input
	controls.manual_slow = is_player and not has_finished and input_enabled and not is_out_of_play() \
		and InputMap.has_action("slow_down") and Input.is_action_pressed("slow_down")
	controls.attack = is_player and not has_finished and input_enabled and not is_out_of_play() \
		and InputMap.has_action("attack") and Input.is_action_pressed("attack")
	# İmmortal AI: Atak hep basılı (pit / bitiş / yarış dışı hariç).
	if not is_player and ai_driver != null and ai_driver.always_attack and not has_finished and not is_out_of_play() \
			and pit_state == PitState.ON_TRACK:
		controls.attack = true
	attack_active = controls.attack and race_started and not _launch_waiting and _start_delay <= 0.0
	if is_retired:
		# Yarış dışı araç pist kenarına çekilip durur.
		lateral_velocity = 0.0
		slide_velocity = 0.0
		lateral_pos = move_toward(lateral_pos, 1.0 if lateral_pos >= 0.0 else -1.0, dt * 0.8)
	elif is_in_pit():
		lateral_velocity = 0.0
		slide_velocity = 0.0

	if tire_wear_enabled:
		_refresh_tire_modifiers()
	if race_started:
		race_clock += dt
		var previous_distance: float = distance_on_track
		if is_retired:
			current_speed = maxf(current_speed - RETIRE_DECEL * dt, 0.0)
			is_braking = current_speed > 0.0
		elif _launch_waiting:
			_update_launch(dt)
		elif _start_delay > 0.0:
			_start_delay -= dt
		elif pit_state != PitState.ON_TRACK:
			_update_pit_speed(dt)
		else:
			_update_on_track(dt)
		# Pit / yarış dışı / start beklemesi: savrulma açısı yumuşakça sıfırlanır (pistte _update_on_track çağırır).
		if is_retired or _start_delay > 0.0 or pit_state != PitState.ON_TRACK:
			oversteer.step(self, dt, 0.0, 0.0, 0.0, 100.0)
		_advance(dt)
		if tire_wear_enabled:
			_update_pit_state(previous_distance, dt)
	else:
		current_speed = 0.0
		is_braking = false
	_update_surface_state()

	# Fizik durumu kaydedilir; ekrana update_visual (_process) interpolasyonla çizer.
	_update_transform(false)


## Görsel güncelleme (_process): iki fizik tick'i arasında interpolasyon + görsel efektler.
## Fiziği okumaz/değiştirmez (deterministik fizikten bağımsız).
func update_visual(delta: float) -> void:
	if spline == null:
		return
	var fraction: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	if is_inside_tree():
		global_transform = _xf_prev.interpolate_with(_xf_curr, fraction)
	visual_distance = spline.wrap_distance(_vis_dist_prev + spline.distance_delta(_vis_dist_prev, _vis_dist_curr) * fraction)
	visual_lateral = lerpf(_vis_lat_prev, _vis_lat_curr, fraction)
	visual_slip = lerpf(_slip_prev, _slip_curr, fraction)
	visual.set_kerb_vibration(minf(_rumble_intensity, 1.0))
	# multipliers.is_card_boosting (+ süreli add_modifier hız etkileri) -> arka ERS ışığı.
	visual.set_pit_limiter_active(is_in_pit())
	_update_body_attitude(delta)
	visual.update_visuals(delta, current_speed, steer_input, is_braking, is_overtake_mode, is_card_boosting(), is_on_kerb)


## Gövde duruşu (görsel): viraj kayma açısı + understeer + yüzey yalpalaması → visual düğümünün Y dönüşü.
func _update_body_attitude(delta: float) -> void:
	_attitude_time += delta
	var target_yaw: float = 0.0
	var lat_accel: float = 0.0
	if not is_out_of_play() and current_speed > 3.0:
		# Sola dönüşte path_curvature > 0 → yanal ivme > 0 → burun sola (+Y dönüşü).
		var k_body: float = physics.grip_curvature(self)
		lat_accel = current_speed * current_speed * k_body
		target_yaw = clampf(lat_accel / ATTITUDE_REF_ACCEL, -1.0, 1.0) * ATTITUDE_CORNER_YAW
		if understeer_excess > 0.0 and k_body != 0.0:
			target_yaw += signf(k_body) * clampf(understeer_excess / ATTITUDE_UNDERSTEER_REF, 0.0, 1.0) * ATTITUDE_UNDERSTEER_YAW
		var speed_factor: float = clampf(current_speed / 40.0, 0.2, 1.0)
		if is_on_grass:
			target_yaw += (sin(_attitude_time * 5.3) * 0.7 + sin(_attitude_time * 8.9 + 1.7) * 0.3) * ATTITUDE_GRASS_WOBBLE * speed_factor
		elif _rumble_intensity > 0.0:
			target_yaw += sin(_attitude_time * 13.0) * ATTITUDE_KERB_WOBBLE * minf(_rumble_intensity, 1.0) * speed_factor
	target_yaw = clampf(target_yaw, -ATTITUDE_MAX_YAW, ATTITUDE_MAX_YAW)
	var blend: float = 1.0 - exp(-ATTITUDE_RESPONSE * delta)
	visual_attitude_yaw = lerpf(visual_attitude_yaw, target_yaw, blend)
	visual_lateral_g = lerpf(visual_lateral_g, clampf(lat_accel / ATTITUDE_REF_ACCEL, -1.0, 1.0), blend)
	visual.rotation.y = visual_attitude_yaw + visual_slip


## Hava koridoru, otomatik Overtake (DRS+ERS), savunma/bloklama ve yan yana temas.
## Öncelik: önce tüm araçlar için bu fonksiyon, ardından physics_step çağrılır.
func process_car_interactions(other_cars: Array[F1Car], delta: float) -> void:
	if spline == null:
		return
	var track_length: float = spline.get_total_length()
	is_in_slipstream = false
	side_block_left = -INF
	side_block_right = INF
	slipstream_intensity = 0.0
	is_blocked = false
	_block_speed = INF
	var overtake_candidate: bool = false
	var clean_air: bool = true
	var close_following: bool = false
	# Pit yolundaki veya yarış dışı araç ana pistteki araçlarla bloklama / koridor / temas yaşamaz.
	if is_out_of_play():
		_relative_order.clear()
		is_clean_air = true
		is_close_following = false
		overtake_charge = 0.0
		return

	for other: F1Car in other_cars:
		if other == self:
			continue
		var key: int = other.get_instance_id()
		if other.is_out_of_play():
			_relative_order.erase(key)
			continue
		var long_diff: float = spline.distance_delta(distance_on_track, other.distance_on_track)
		# 22 araç optimizasyonu: uzaktaki araçları hemen atla.
		if absf(long_diff) > INTERACTION_RANGE:
			_relative_order.erase(key)
			continue

		var lat_diff_m: float = (other.lateral_pos - lateral_pos) * _usable_half_width
		var abs_lat: float = absf(lat_diff_m)
		# Ulaşılabilir yol tahmini: yan yana (±SIDE_LONG m) araçlar yanal hareketi sınırlar (içinden geçilemez).
		if absf(long_diff) < SIDE_BLOCK_LONG and abs_lat < SIDE_BLOCK_LAT:
			var other_n: float = other.lateral_pos * _usable_half_width
			if lat_diff_m > 0.0:
				side_block_right = minf(side_block_right, other_n - SIDE_BLOCK_GAP)
			else:
				side_block_left = maxf(side_block_left, other_n + SIDE_BLOCK_GAP)

		# Sollama tespiti (histerezisli): rakip en az OVERTAKE_DETECT_MARGIN öndeyken
		# en az aynı mesafe arkaya düştüğünde sayılır; yan yana salınımlar sayılmaz.
		var order_state: int = 0
		if long_diff > OVERTAKE_DETECT_MARGIN:
			order_state = 1
		elif long_diff < -OVERTAKE_DETECT_MARGIN:
			order_state = -1
		if _relative_order.has(key):
			var previous_state: int = _relative_order[key]
			if order_state == 0:
				order_state = previous_state
			elif previous_state == 1 and order_state == -1 and race_started and not has_finished:
				if absf(total_distance - other.total_distance) < track_length * 0.5:
					overtakes_made += 1
					overtake_completed.emit(self, other)
					if _drv_overtake_boost_pct > 0.0:
						_overtake_boost_timer = DriverDatabase.ON_OVERTAKE_BOOST_TIME
						_passive_notify_cooldown = 0.0
						_notify_driver_passive("overtake_boost")
		_relative_order[key] = order_state

		# Aşama 13: Sarı / VSC / Güvenlik Aracı altında sollama yasak — öndeki araç her şeritte bloklar.
		if not overtaking_allowed and long_diff > 0.0 and long_diff <= BLOCK_MAX_GAP + 4.0 and current_speed >= other.current_speed:
			is_blocked = true
			_block_speed = minf(_block_speed, other.current_speed)

		# 0) Temiz hava / yakın takip (aynı döngüde, ek maliyetsiz)
		if long_diff > 0.0 and abs_lat < AIR_LANE_LATERAL:
			if long_diff <= CLEAN_AIR_RANGE:
				clean_air = false
			if long_diff <= CLOSE_FOLLOW_RANGE:
				close_following = true

		# 1) Hava koridoru
		if long_diff >= SLIP_MIN_GAP and long_diff <= SLIP_MAX_GAP and abs_lat < SLIP_LATERAL:
			var intensity: float = lerpf(1.0, 0.55, (long_diff - SLIP_MIN_GAP) / (SLIP_MAX_GAP - SLIP_MIN_GAP))
			if intensity > slipstream_intensity:
				slipstream_intensity = intensity
				is_in_slipstream = true

		# 2) Overtake modu yaklaşma koşulu
		if long_diff >= OVERTAKE_MIN_GAP and long_diff <= OVERTAKE_MAX_GAP and abs_lat < OVERTAKE_LATERAL:
			overtake_candidate = true

		# 3) Savunma / bloklama: öndeki aracın içinden geçilemez.
		if long_diff >= BLOCK_MIN_GAP and long_diff <= BLOCK_MAX_GAP and abs_lat < BLOCK_LATERAL:
			if current_speed >= other.current_speed:
				is_blocked = true
				_block_speed = minf(_block_speed, other.current_speed)
			if long_diff < CAR_LENGTH and absf(long_diff) >= CONTACT_LONG:
				_shift_distance(-(CAR_LENGTH - long_diff))

		# 4) Yan yana temas: yumuşak yana itme, iç içe geçme yok.
		if absf(long_diff) < CONTACT_LONG and abs_lat < CONTACT_LATERAL:
			var penetration: float = CONTACT_LATERAL - abs_lat
			var direction: float = -signf(lat_diff_m)
			if direction == 0.0:
				direction = 1.0 if get_instance_id() > key else -1.0
			# Rakip pist kenarına sıkıştıysa (kendi tarafına itilemiyorsa) payın tamamını üstlen.
			var share: float = 0.5
			if absf(other.lateral_pos) >= 0.999 and signf(other.lateral_pos) == -direction:
				share = 1.0
			# turn-physics: temas aracı kerb'e / çime itebilir; yalnızca pist sınırı (bariyer) durdurur.
			lateral_pos = _clamp_to_track_limits(lateral_pos + direction * penetration * share / _usable_half_width)
			if signf(lateral_velocity) != direction:
				lateral_velocity = direction * 1.2
			_contact_timer = 0.3
			var loss: float = CONTACT_SPEED_LOSS * _part_contact_loss_mult * _card_contact_loss_mult * _drv_contact_loss_mult
			current_speed = maxf(current_speed * (1.0 - loss * delta), 0.0)

	is_clean_air = clean_air
	is_close_following = close_following

	# Otomatik Overtake modu şarjı (virajda değilken, bekleme süresi bittiyse).
	if not is_overtake_mode and not has_finished:
		var straight_enough: bool = spline.get_curvature_at(distance_on_track) < OVERTAKE_MAX_CURVATURE
		if overtake_candidate and straight_enough and overtake_cooldown <= 0.0 and race_started and drs_allowed:
			overtake_charge = minf(overtake_charge + delta / OVERTAKE_CHARGE_TIME * _card_charge_mult, 1.0)
			if overtake_charge >= 1.0:
				_activate_overtake_mode()
		else:
			overtake_charge = maxf(overtake_charge - delta / 1.2, 0.0)


# ==============================================================================
# İÇ MANTIK
# ==============================================================================
func _activate_overtake_mode() -> void:
	is_overtake_mode = true
	overtake_charge = 0.0
	_overtake_duration_total = OVERTAKE_DURATION * _part_ers_duration_mult * get_modifier_multiplier("ers_power") + _card_overtake_duration_add + _drv_overtake_duration_add
	overtake_timer = _overtake_duration_total
	overtake_mode_triggered.emit(self)


func _update_overtake_state(dt: float) -> void:
	if is_overtake_mode:
		overtake_timer -= dt
		if overtake_timer <= 0.0:
			overtake_timer = 0.0
			is_overtake_mode = false
			overtake_cooldown = OVERTAKE_COOLDOWN
	elif overtake_cooldown > 0.0:
		# MGU-K kartı: bekleme sayacı daha hızlı akar (gerçek süre = OVERTAKE_COOLDOWN · çarpan).
		# Böylece HUD'daki "BEKLEME" barı (overtake_cooldown / OVERTAKE_COOLDOWN) doğru kalır.
		overtake_cooldown = maxf(overtake_cooldown - dt / maxf(_card_cooldown_mult * _part_ers_cooldown_mult * _drv_cooldown_mult, 0.1), 0.0)


func _update_modifiers(dt: float) -> void:
	for i: int in range(active_modifiers.size() - 1, -1, -1):
		var modifier: Dictionary = active_modifiers[i]
		if float(modifier["duration"]) <= 0.0:
			continue
		modifier["remaining"] = float(modifier["remaining"]) - dt
		if float(modifier["remaining"]) <= 0.0:
			active_modifiers.remove_at(i)


# ==============================================================================
# TURN-PHYSICS — PİST ÜSTÜ ADIM
# ==============================================================================
## Pist üstü bir sabit tick:
##   1) CarPhysics ileri tahmin → gerçek yay yarıçapından hedef hız (otomatik gaz/fren için)
##   2) Bayrak / Güvenlik Aracı / pit / finiş sınırları hedefe üst sınır olarak uygulanır
##   3) Kontrol katmanı: otomatik pilot gaz/freni doldurur; oyuncu düzlükte "Yavaşla" ekleyebilir
##   4) Yatay adım (direksiyon + understeer + pist sınırı), sonra boyuna adım (gaz/fren + kayıplar)
func _update_on_track(dt: float) -> void:
	var top: float = get_effective_top_speed()
	# Fren: pilot pasifi + Karbon Fren Diskleri kartı fren noktasını geciktirir.
	var decel: float = physics.brake_decel * get_modifier_multiplier("braking") * (1.0 + _part_late_braking + _card_late_braking) * _tire_brake_mult
	var corner_scale: float = get_corner_scale()
	var mech_grip: float = float(_calibration.get("grip", MECHANICAL_GRIP))
	var aero: float = float(_calibration.get("aero", 0.0))

	# Performans (22 araç): AI araçları ileri tahmini iki tick'te bir yapar (grid sırasına göre dönüşümlü,
	# deterministik); aradaki tick'te son hedef kullanılır. Oyuncu her tick hesaplar.
	_target_tick += 1
	var physics_target: float = _cached_physics_target
	if is_player:
		_update_local_ideal()
	if is_player or _cached_physics_target < 0.0 or (_target_tick + grid_position) % 2 == 0:
		physics_target = physics.compute_target_speed(self, corner_scale, mech_grip, aero, decel, top, dt * (1.0 if is_player else 2.0))
		_cached_physics_target = physics_target
	var target: float = minf(top, physics_target)
	if has_finished:
		target *= FINISHED_PACE_FACTOR
	# Pit planlandıysa gerçek F1 gibi pit giriş çizgisine 80 km/s ile varacak şekilde önceden fren.
	if pit_requested and tire_wear_enabled:
		var to_entry: float = spline.wrap_distance(spline.get_pit_entry_distance() - distance_on_track)
		if to_entry < 600.0:
			target = minf(target, sqrt(PIT_LANE_SPEED * PIT_LANE_SPEED + 2.0 * decel * 0.85 * to_entry))
	# Aşama 13: bayrak hız sınırı (Sarı sektör 0.82x, VSC 0.64x, Güvenlik Aracı 0.52x).
	if flag_speed_cap_mult < 0.999:
		target = minf(target, top * flag_speed_cap_mult)
	# Güvenlik Aracı konvoyu: hedef konuma göre yetiş / bekle (araçlar arası < 8 m).
	if safety_car_target_dist >= 0.0:
		var gap_error: float = spline.distance_delta(distance_on_track, safety_car_target_dist)
		var convoy: float = safety_car_speed + clampf(gap_error * 0.7, -safety_car_speed * 0.7, SC_CATCHUP_SPEED)
		target = minf(target, maxf(convoy, 0.0))
	auto_target_speed = target

	# Yatay sürtünme (scrub): gerçek yatay hız = bir önceki tick'in başından bu yana yatay yer değiştirme / dt
	# (o tick'in direksiyon hareketi + araçlar arası temas itmesi; understeer kayması çıkarılır). 1 tick gecikmeli,
	# deterministik. Önceki tick pist üstü değilse (pit, start bekleme, yerleştirme) ölçüm yok sayılır.
	scrub_lateral_speed = 0.0
	if _scrub_prev_tick == _physics_tick - 1:
		scrub_lateral_speed = CarPhysics.measure_lateral_speed(lateral_pos, _scrub_prev_lat, get_usable_half_width(), _scrub_prev_slide, dt)
	_scrub_prev_lat = lateral_pos
	_scrub_prev_tick = _physics_tick
	scrub_decel = physics.scrub_decel(physics.scrub_coefficient(spline, distance_on_track), scrub_lateral_speed)
	scrub_speed_cap = physics.scrub_speed_cap(target, scrub_lateral_speed)

	# Kontrol katmanı (otomatik pilot). Gaz: tam gaz ivmesi × yüzey çekişi.
	var accel_bonus: float = 0.0
	if is_in_slipstream:
		accel_bonus += SLIP_ACCEL_BONUS * slipstream_intensity * _card_slip_mult * _part_slip_mult * _drv_slip_mult
	if is_overtake_mode:
		accel_bonus += OVERTAKE_ACCEL_BONUS * _part_ers_power_mult
	var launch: float = BASE_LAUNCH_ACCEL * _part_accel_mult * get_modifier_multiplier("acceleration") * (1.0 + accel_bonus) * _card_accel_mult * _get_driver_accel_mult() * _tire_accel_mult
	var accel_now: float = _accel_at(current_speed, top, launch) * physics.get_traction(surface)
	var brake_now: float = physics.available_brake_decel(self, decel, corner_scale, mech_grip, aero)
	physics.fill_auto_controls(controls, current_speed, target, top, accel_now, brake_now, dt, scrub_speed_cap)
	# Oyuncu "Yavaşla" (S / ↓): yalnızca düzlükte ve otomatik fren devrede değilken. Virajda yok sayılır.
	if controls.manual_slow and controls.brake < 0.01 and physics.is_straight(spline, distance_on_track):
		controls.throttle = 0.0
		controls.brake = physics.manual_slow_brake
	# Savrulma (Adım 2): tutuş kullanımı + sürücü türüne göre risk; spin sırasında gaz/fren yok (yavaşlama spinden).
	var a_max: float = physics.max_lateral_accel(current_speed, physics.get_surface_grip(surface), corner_scale, mech_grip, aero)
	var usage: float = current_speed * current_speed * absf(physics.grip_curvature(self)) / maxf(a_max, 0.1)
	var risk: float = 1.0
	var mistake_rate: float = 0.0
	if is_player:
		risk = CarOversteer.AUTO_LINE_RISK if auto_line_steering and not attack_active else 1.0
	elif ai_driver != null:
		mistake_rate = ai_driver.mistake_rate
	oversteer.step(self, dt, usage, risk, mistake_rate, tire_health if tire_wear_enabled else 100.0, is_player)
	if oversteer.is_spinning:
		controls.throttle = 0.0
		controls.brake = 0.0
	is_braking = controls.brake > 0.02

	physics.step_lateral(self, dt, corner_scale, mech_grip, aero)
	# Spin: araç virajın dışına kayar (pist sınırı / bariyer yine geçerli).
	if oversteer.spin_drift != 0.0:
		lateral_pos = _clamp_to_track_limits(lateral_pos + oversteer.spin_drift / get_usable_half_width() * dt)
	# Bu tick'te konuma eklenen understeer kayma hızı (sonraki ölçümde direksiyon hareketinden ayrılır).
	_scrub_prev_slide = slide_velocity
	physics.step_longitudinal(self, dt, top, accel_now, brake_now, _card_kerb_loss_mult * _part_kerb_loss_mult * _drv_kerb_loss_mult)
	# Savrulma hız kaybı (kayma açısına bağlı; spinde sert).
	if oversteer.extra_decel > 0.0:
		var floor_speed: float = CarOversteer.SPIN_EXIT_SPEED if oversteer.is_spinning else 0.0
		current_speed = maxf(current_speed - oversteer.extra_decel * dt, minf(current_speed, floor_speed))

	if is_blocked and current_speed > _block_speed:
		current_speed = _block_speed

	# Pilot geç frenlemesi (Verstappen, Leclerc, Sainz, Tsunoda...): fren bölgesi başlangıcı telemetriye,
	# fren bölgesi bitişi viraj çıkışı ivmesine bağlanır (gerçekçi küçük ek ivme, 1.2 sn).
	if late_braking_bonus >= 0.05 or _card_late_braking > 0.0:
		if is_braking and not _was_braking and current_speed > 30.0 and late_braking_bonus >= 0.05:
			_notify_driver_passive("late_braking")
		elif not is_braking and _was_braking:
			_corner_exit_timer = CORNER_EXIT_TIME
	_was_braking = is_braking


## Viraj tutuş çarpanı: parça + kart + temiz hava (toplam en fazla 1.18x) · etkiler · pilot · lastik.
func get_corner_scale() -> float:
	return minf(_part_corner_mult * _card_corner_mult * _get_clean_air_mult(), MAX_TOTAL_CORNER_MULT) \
		* get_modifier_multiplier("cornering") * pace_multiplier * cornering_multiplier * _tire_corner_mult


## Otomatik pilotun viraj limit payı: oyuncu CarPhysics.target_margin; AI pilot seviyesine göre
## (Profesyonel 0.955 → Elit 0.98; İmmortal Atak payı ATTACK_MARGIN). Fizik aynıdır, yalnızca sürücünün ne kadar zorladığı değişir.
func get_target_margin() -> float:
	if not is_player and ai_driver != null:
		# Dar sokak pistinde (duvarlar arası, kaçış alanı az) AI biraz daha temkinli.
		var street_caution: float = 0.02 if spline != null and spline.is_street_circuit() else 0.0
		if attack_active:
			return ATTACK_MARGIN - street_caution
		return minf(ai_driver.corner_margin, physics.target_margin) - street_caution
	if attack_active:
		return ATTACK_MARGIN
	if auto_line_steering:
		return minf(AUTO_LINE_MARGIN, physics.target_margin)
	return physics.target_margin


## Direksiyon çevikliği (kart × parça).
func get_agility_mult() -> float:
	return _card_agility_mult * _part_agility_mult


## Direksiyon (lateral_velocity) + understeer kayması (slide_velocity) toplam yatay hız (m/sn).
func get_total_lateral_velocity() -> float:
	return lateral_velocity + slide_velocity


func get_surface_name() -> String:
	return CarPhysics.SURFACE_NAMES[clampi(surface, 0, CarPhysics.SURFACE_NAMES.size() - 1)]


## Yüzey tespiti + sinyaller (surface_changed, kerb_rumble, track_limits_exceeded).
func _update_surface_state() -> void:
	var new_surface: int = CarPhysics.Surface.ASPHALT
	if not is_out_of_play() and spline != null:
		new_surface = physics.surface_at(spline, distance_on_track, lateral_pos)
	if new_surface != surface:
		var previous: int = surface
		surface = new_surface
		is_on_kerb = surface == CarPhysics.Surface.KERB
		is_on_grass = surface == CarPhysics.Surface.GRASS
		surface_changed.emit(self, surface)
		if is_on_grass and previous != CarPhysics.Surface.GRASS and race_started and not has_finished:
			var side: int = 1 if lateral_pos >= 0.0 else -1
			track_limit_events.append({"lap": current_lap, "distance": distance_on_track, "race_time": race_clock, "side": side})
			track_limits_exceeded.emit(self, distance_on_track, side)
	var rumble: float = physics.rumble_intensity(surface, current_speed)
	if absf(rumble - _rumble_intensity) > 0.05 or ((rumble == 0.0) != (_rumble_intensity == 0.0)):
		_rumble_intensity = rumble
		kerb_rumble.emit(self, rumble)


func _clamp_to_track_limits(lat: float) -> float:
	var side: float = 1.0 if lat >= 0.0 else -1.0
	var limit: float = spline.get_track_limit_lateral(distance_on_track, side)
	return clampf(lat, -limit, limit)


func _reset_turn_physics() -> void:
	_cached_physics_target = -1.0
	_target_tick = 0
	slide_velocity = 0.0
	path_curvature = 0.0
	actual_curvature = 0.0
	corner_limit_speed = INF
	understeer_excess = 0.0
	is_at_track_limit = false
	scrub_lateral_speed = 0.0
	scrub_decel = 0.0
	scrub_speed_cap = INF
	_scrub_prev_tick = -10
	controls.reset()
	surface = CarPhysics.Surface.ASPHALT
	is_on_kerb = false
	is_on_grass = false
	_rumble_intensity = 0.0


static func _accel_at(speed: float, top: float, launch_accel: float) -> float:
	var ratio: float = speed / maxf(top * DRAG_ASYMPTOTE_FACTOR, 1.0)
	return maxf(launch_accel * (1.0 - pow(ratio, ACCEL_CURVE_EXPONENT)), MIN_ACCEL)


func _advance(dt: float) -> void:
	var move: float = current_speed * dt
	distance_on_track = spline.wrap_distance(distance_on_track + move)
	total_distance += move
	current_lap_time += dt
	_record_timing()

	var track_length: float = spline.get_total_length()
	# GP lastik aşınması: yalnızca ana pistte, kat edilen mesafeye göre (bordürde ×1.25).
	if tire_wear_enabled and pit_state == PitState.ON_TRACK and move > 0.0:
		var wear: float = move / track_length * (100.0 / maxf(_tire_base_life, 1.0)) * get_tire_wear_multiplier()
		if is_on_kerb:
			wear *= KERB_WEAR_FACTOR
		if attack_active:
			wear *= ATTACK_TIRE_WEAR
		tire_health = maxf(tire_health - wear, 0.0)

	while total_distance >= float(current_lap) * track_length:
		if tire_wear_enabled:
			tire_age_laps += 1
		var overshoot: float = total_distance - float(current_lap) * track_length
		var overshoot_time: float = overshoot / maxf(current_speed, 1.0)
		var lap_time: float = maxf(current_lap_time - overshoot_time, 0.0)
		last_lap_time = lap_time
		if _lap_time_invalid:
			_lap_time_invalid = false
			lap_time = maxf(lap_time, best_lap_time * 1.5 if best_lap_time > 0.0 else lap_time + 60.0)
			last_lap_time = lap_time
		if best_lap_time <= 0.0 or lap_time < best_lap_time:
			best_lap_time = lap_time
		var completed: int = current_lap
		current_lap += 1
		current_lap_time = overshoot_time
		lap_completed.emit(self, completed, lap_time)


func _record_timing() -> void:
	var target_index: int = int(floor((total_distance + TIMING_OFFSET) / TIMING_SPACING))
	while _timing.size() <= target_index:
		_timing.append(race_clock)


func _shift_distance(amount: float) -> void:
	distance_on_track = spline.wrap_distance(distance_on_track + amount)
	total_distance += amount


## Son fizik tick'inin dünya dönüşümü (interpolasyonsuz). Zamana karşı hayalet kaydı okur.
func get_physics_transform() -> Transform3D:
	return _xf_curr


## Fizik durumundan dünya dönüşümü. teleport = true (yerleştirme / kayıt / kırmızı bayrak):
## interpolasyon sıfırlanır ve düğüm hemen taşınır. false (fizik tick'i): yalnızca hedef kaydedilir,
## ekrana update_visual çizer.
func _update_transform(teleport: bool = true) -> void:
	if spline == null:
		return
	var forward: Vector3 = spline.get_forward_at(distance_on_track)
	# turn-physics: kerb / çimde |lat| > 1 olabilir — kırpmasız konum.
	var world_position: Vector3 = spline.get_world_position_free(distance_on_track, lateral_pos, TrackSpline.CAR_TRACK_MARGIN)
	if pit_blend > 0.0:
		var lane: Vector3 = spline.get_pit_lane_position(distance_on_track)
		lane.y = world_position.y
		world_position = world_position.lerp(lane, clampf(pit_blend, 0.0, 1.0))
	var heading: float = clampf(atan2(get_total_lateral_velocity(), maxf(current_speed, 6.0)), -0.4, 0.4)
	var orient: Basis = Basis(Vector3.UP, -heading) * Basis.looking_at(forward, Vector3.UP)
	var xf: Transform3D = Transform3D(orient, world_position)
	if teleport:
		_xf_prev = xf
		_xf_curr = xf
		_vis_dist_prev = distance_on_track
		_vis_dist_curr = distance_on_track
		_vis_lat_prev = lateral_pos
		_vis_lat_curr = lateral_pos
		visual_distance = distance_on_track
		visual_lateral = lateral_pos
		visual_attitude_yaw = 0.0
		oversteer.reset()
		_slip_prev = 0.0
		_slip_curr = 0.0
		visual_slip = 0.0
		visual_lateral_g = 0.0
		if visual != null:
			visual.rotation.y = 0.0
		if is_inside_tree():
			global_transform = xf
		else:
			transform = xf
	else:
		_xf_prev = _xf_curr
		_xf_curr = xf
		_vis_dist_prev = _vis_dist_curr
		_vis_dist_curr = distance_on_track
		_vis_lat_prev = _vis_lat_curr
		_vis_lat_curr = lateral_pos
		_slip_prev = _slip_curr
		_slip_curr = oversteer.slip
		# Spin bitişinde açı 2π sarılır: interpolasyon geri dönmesin.
		if absf(_slip_curr - _slip_prev) > PI:
			_slip_prev += TAU * signf(_slip_curr - _slip_prev)


# ==============================================================================
# GP LASTİK & PİT STOP (Aşama 12)
# ==============================================================================
## GP lastiklerini etkinleştirir. Pit kutusu, start çizgisinden ~15 m sonra ile pit çıkışından ~80 m
## önce arasında grid sırasına göre 22 araca dağıtılır (pencere çok kısaysa pencerenin %35–70'i).
func configure_gp_tires(enabled: bool, starting_compound: int, vip_pit_bonus: float = 0.0) -> void:
	tire_wear_enabled = enabled
	_vip_pit_bonus = vip_pit_bonus
	_set_compound(starting_compound)
	tire_health = 100.0
	tire_age_laps = 0
	compounds_used.clear()
	compounds_used.append(tire_compound)
	compound_history.clear()
	compound_history.append(tire_compound)
	pit_stops_made = 0
	pit_state = PitState.ON_TRACK
	pit_requested = false
	pit_blend = 0.0
	pit_stopped_this_pass = false
	next_pit_compound = _default_next_compound()
	if spline != null:
		var length: float = spline.get_total_length()
		var entry: float = spline.get_pit_entry_distance()
		var window: float = spline.get_pit_window_length()
		var lo: float = (length - entry) + 15.0
		var hi: float = window - 80.0
		if hi - lo < 40.0:
			lo = window * 0.35
			hi = window * 0.70
		var slot: float = float(clampi(grid_position - 1, 0, 21)) / 21.0
		_pit_box_local = lerpf(lo, hi, slot)
		pit_box_distance = spline.wrap_distance(entry + _pit_box_local)
	_refresh_tire_modifiers()


func request_pit(target_compound: int) -> void:
	if not tire_wear_enabled or has_finished:
		return
	next_pit_compound = clampi(target_compound, 0, 2)
	pit_requested = true


func cancel_pit_request() -> void:
	if pit_state == PitState.ON_TRACK:
		pit_requested = false


func set_next_pit_compound(target_compound: int) -> void:
	next_pit_compound = clampi(target_compound, 0, 2)


## Geliştirici "+N tur" testi: geçen turlar kadar aşınma ve lastik yaşı uygular.
func apply_simulated_laps(laps: int) -> void:
	if not tire_wear_enabled or laps <= 0:
		return
	tire_health = maxf(tire_health - float(laps) * (100.0 / maxf(_tire_base_life, 1.0)) * get_tire_wear_multiplier(), 0.0)
	tire_age_laps += laps
	_refresh_tire_modifiers()


## Simülasyon / Kırmızı Bayrak için anında lastik değişimi (pit yolu süresi olmadan).
func simulate_instant_pit(compound: int, count_as_stop: bool = true) -> void:
	_set_compound(compound)
	tire_health = 100.0
	tire_age_laps = 0
	if count_as_stop:
		pit_stops_made += 1
	if not compounds_used.has(tire_compound):
		compounds_used.append(tire_compound)
	compound_history.append(tire_compound)
	pit_requested = false
	next_pit_compound = _default_next_compound()
	_refresh_tire_modifiers()


func is_in_pit() -> bool:
	return pit_state != PitState.ON_TRACK


func has_satisfied_two_compound_rule() -> bool:
	return compounds_used.size() >= 2


func get_tire_status() -> Dictionary:
	return {"compound": tire_compound, "health": tire_health, "age": tire_age_laps, "stops": pit_stops_made,
		"two_compound": has_satisfied_two_compound_rule(), "pit_state": pit_state}


func _set_compound(compound: int) -> void:
	tire_compound = clampi(compound, 0, 2)
	var specs: Dictionary = TireStrategyManager.get_compound_specs(tire_compound)
	_tire_base_life = float(specs["base_life_laps"])
	_tire_spec_top = float(specs["top_speed_mult"])
	_tire_spec_corner = float(specs["corner_grip_mult"])
	_tire_spec_accel = float(specs["accel_mult"])
	if visual != null and visual.has_method("set_tire_compound_color"):
		visual.set_tire_compound_color(specs["color"])


## Varsayılan sonraki hamur: mevcut hamurdan farklı (2 hamur kuralı için).
func _default_next_compound() -> int:
	match tire_compound:
		GameConstants.TireCompound.SOFT:
			return GameConstants.TireCompound.MEDIUM
		GameConstants.TireCompound.MEDIUM:
			return GameConstants.TireCompound.HARD
	return GameConstants.TireCompound.MEDIUM


func _refresh_tire_modifiers() -> void:
	if not tire_wear_enabled:
		_tire_top_mult = 1.0
		_tire_corner_mult = 1.0
		_tire_accel_mult = 1.0
		_tire_brake_mult = 1.0
		return
	var wear: Dictionary = TireStrategyManager.get_wear_modifiers(tire_health)
	_tire_top_mult = _tire_spec_top * float(wear["top_speed_mult"])
	_tire_corner_mult = _tire_spec_corner * float(wear["corner_mult"])
	_tire_accel_mult = _tire_spec_accel * float(wear["accel_mult"])
	_tire_brake_mult = float(wear["brake_mult"])


## Pit penceresi içindeki yerel konum (pit girişinden itibaren metre).
func _pit_local(distance: float) -> float:
	return spline.wrap_distance(distance - spline.get_pit_entry_distance())


## Pit durum geçişleri (her karede _advance sonrası). Konum tabanlıdır; sarma (wrap) güvenlidir.
func _update_pit_state(previous_distance: float, dt: float) -> void:
	var window: float = spline.get_pit_window_length()
	var local: float = _pit_local(distance_on_track)
	match pit_state:
		PitState.ON_TRACK:
			if pit_requested and not has_finished:
				var step: float = spline.wrap_distance(distance_on_track - previous_distance)
				var to_entry: float = spline.wrap_distance(spline.get_pit_entry_distance() - previous_distance)
				if to_entry > 0.0 and to_entry <= step and step < spline.get_total_length() * 0.5:
					pit_state = PitState.ENTERING_PIT
					pit_stopped_this_pass = false
					is_overtake_mode = false
					overtake_charge = 0.0
					pit_entry_started.emit(self)
		PitState.ENTERING_PIT:
			pit_blend = clampf(local / PIT_BLEND_DISTANCE, 0.0, 1.0)
			if local >= PIT_BLEND_DISTANCE:
				pit_blend = 1.0
				pit_state = PitState.IN_PIT_LANE
		PitState.IN_PIT_LANE:
			pit_blend = 1.0
			if not pit_stopped_this_pass and local >= _pit_box_local - 0.3:
				pit_state = PitState.IN_PIT_BOX
				current_speed = 0.0
				pit_box_duration = TireStrategyManager.calculate_pit_box_duration(_vip_pit_bonus, is_player)
				pit_box_timer = pit_box_duration
				pit_box_started.emit(self, pit_box_duration, next_pit_compound)
			elif local >= window - PIT_BLEND_DISTANCE:
				pit_state = PitState.EXITING_PIT
				lateral_pos = PIT_EXIT_LATERAL
				lateral_velocity = 0.0
		PitState.IN_PIT_BOX:
			current_speed = 0.0
			pit_box_timer -= dt
			if pit_box_timer <= 0.0:
				_complete_pit_stop()
		PitState.EXITING_PIT:
			pit_blend = clampf((window - local) / PIT_BLEND_DISTANCE, 0.0, 1.0)
			if local >= window:
				_finish_pit_exit()
	# Güvenlik: pencerenin dışına taşan araç piste döner (takılma olmaz).
	if pit_state == PitState.IN_PIT_LANE and local > window + 5.0:
		_finish_pit_exit()


func _complete_pit_stop() -> void:
	_set_compound(next_pit_compound)
	tire_health = 100.0
	tire_age_laps = 0
	pit_stops_made += 1
	if not compounds_used.has(tire_compound):
		compounds_used.append(tire_compound)
	pit_requested = false
	pit_stopped_this_pass = true
	last_pit_duration = pit_box_duration
	compound_history.append(tire_compound)
	pit_state = PitState.IN_PIT_LANE
	next_pit_compound = _default_next_compound()
	_refresh_tire_modifiers()
	pit_stop_completed.emit(self, tire_compound, pit_box_duration)


func _finish_pit_exit() -> void:
	pit_state = PitState.ON_TRACK
	pit_blend = 0.0
	lateral_pos = PIT_EXIT_LATERAL
	_relative_order.clear()
	pit_exit_completed.emit(self)


## Pit yolu hızı: 80 km/s limit; kutuya yaklaşırken fren zarfıyla durur.
func _update_pit_speed(dt: float) -> void:
	is_braking = false
	if pit_state == PitState.IN_PIT_BOX:
		current_speed = 0.0
		return
	var target: float = PIT_LANE_SPEED
	if pit_state == PitState.IN_PIT_LANE and not pit_stopped_this_pass:
		var to_box: float = maxf(_pit_box_local - _pit_local(distance_on_track), 0.0)
		target = minf(target, sqrt(2.0 * PIT_BOX_DECEL * to_box) + 0.3)
	if current_speed > target:
		current_speed = maxf(target, current_speed - BASE_BRAKE_DECEL * 0.6 * dt)
		is_braking = true
	else:
		current_speed = minf(target, current_speed + 9.0 * dt)


## Aşama 13 yarış ortası kayıt için tüm konum / tur / hız / lastik / pit alanları (saf Dictionary).
func get_gp_car_snapshot() -> Dictionary:
	return {
		"car_id": car_id, "grid_position": grid_position,
		"total_distance": total_distance, "distance_on_track": distance_on_track, "current_lap": current_lap,
		"lateral_pos": lateral_pos, "current_speed": current_speed, "race_clock": race_clock,
		"current_lap_time": current_lap_time, "last_lap_time": last_lap_time, "best_lap_time": best_lap_time,
		"overtakes_made": overtakes_made, "has_finished": has_finished, "finish_time": finish_time,
		"tire_wear_enabled": tire_wear_enabled, "tire_compound": tire_compound, "tire_health": tire_health,
		"tire_age_laps": tire_age_laps, "compounds_used": compounds_used.duplicate(), "pit_stops_made": pit_stops_made,
		"pit_state": pit_state, "pit_requested": pit_requested, "next_pit_compound": next_pit_compound,
		"pit_box_timer": pit_box_timer, "pit_box_duration": pit_box_duration, "pit_blend": pit_blend,
		"pit_stopped_this_pass": pit_stopped_this_pass, "overtake_cooldown": overtake_cooldown,
		"compound_history": compound_history.duplicate(), "is_retired": is_retired, "retire_reason": retire_reason,
		"last_pit_duration": last_pit_duration,
	}


func apply_gp_car_snapshot(snap: Dictionary) -> void:
	total_distance = float(snap.get("total_distance", total_distance))
	distance_on_track = spline.wrap_distance(float(snap.get("distance_on_track", distance_on_track))) if spline != null else float(snap.get("distance_on_track", 0.0))
	current_lap = int(snap.get("current_lap", current_lap))
	lateral_pos = clampf(float(snap.get("lateral_pos", lateral_pos)), -1.0, 1.0)
	_reset_turn_physics()
	current_speed = float(snap.get("current_speed", 0.0))
	race_clock = float(snap.get("race_clock", race_clock))
	current_lap_time = float(snap.get("current_lap_time", 0.0))
	last_lap_time = float(snap.get("last_lap_time", 0.0))
	best_lap_time = float(snap.get("best_lap_time", 0.0))
	overtakes_made = int(snap.get("overtakes_made", 0))
	has_finished = bool(snap.get("has_finished", false))
	finish_time = float(snap.get("finish_time", 0.0))
	tire_wear_enabled = bool(snap.get("tire_wear_enabled", tire_wear_enabled))
	_set_compound(int(snap.get("tire_compound", tire_compound)))
	tire_health = float(snap.get("tire_health", 100.0))
	tire_age_laps = int(snap.get("tire_age_laps", 0))
	compounds_used.clear()
	for value: Variant in snap.get("compounds_used", [tire_compound]):
		compounds_used.append(int(value))
	pit_stops_made = int(snap.get("pit_stops_made", 0))
	pit_state = int(snap.get("pit_state", PitState.ON_TRACK))
	pit_requested = bool(snap.get("pit_requested", false))
	next_pit_compound = int(snap.get("next_pit_compound", _default_next_compound()))
	pit_box_timer = float(snap.get("pit_box_timer", 0.0))
	pit_box_duration = float(snap.get("pit_box_duration", 2.6))
	pit_blend = float(snap.get("pit_blend", 0.0))
	pit_stopped_this_pass = bool(snap.get("pit_stopped_this_pass", false))
	overtake_cooldown = float(snap.get("overtake_cooldown", 0.0))
	compound_history.clear()
	for value: Variant in snap.get("compound_history", compounds_used):
		compound_history.append(int(value))
	is_retired = bool(snap.get("is_retired", false))
	retire_reason = String(snap.get("retire_reason", ""))
	last_pit_duration = float(snap.get("last_pit_duration", 0.0))
	if is_retired:
		current_speed = 0.0
	# Pit kutusundan devam: süreyi yeniden başlatmadan kalan süre korunur; pit yolu konumu yerel koordinattan gelir.
	if pit_state == PitState.IN_PIT_BOX:
		current_speed = 0.0
	race_started = true
	_relative_order.clear()
	_timing = PackedFloat32Array()
	_record_timing()
	_refresh_tire_modifiers()
	_update_transform()


# ==============================================================================
# BAYRAKLAR / KAZALAR (Aşama 13)
# ==============================================================================
## Pit yolunda veya yarış dışı: ana pist etkileşimlerine katılmaz.
func is_out_of_play() -> bool:
	return is_retired or tutorial_parked or net_stale or pit_state != PitState.ON_TRACK


## Aracı yarış dışı bırakır (DNF). Araç yavaşlayıp pist kenarında durur.
func retire_car(reason: String) -> void:
	if is_retired or has_finished:
		return
	is_retired = true
	retire_reason = reason
	is_overtake_mode = false
	overtake_charge = 0.0
	pit_requested = false
	_relative_order.clear()
	car_retired.emit(self, reason)


## Bayrak kısıtlarını uygular (RaceControlManager her kare çağırır).
func apply_flag_constraints(cap_mult: float, allow_overtake: bool, allow_drs: bool) -> void:
	flag_speed_cap_mult = clampf(cap_mult, 0.2, 1.0)
	overtaking_allowed = allow_overtake
	drs_allowed = allow_drs
	if not allow_drs and is_overtake_mode:
		is_overtake_mode = false
		overtake_timer = 0.0
		overtake_charge = 0.0


func set_safety_car_target(target_distance: float, sc_speed: float) -> void:
	safety_car_target_dist = target_distance
	safety_car_speed = sc_speed


func clear_safety_car_target() -> void:
	safety_car_target_dist = -1.0
	safety_car_speed = 0.0


## Kırmızı bayrak sonrası 2x2 grid'e diziliş. current_lap korunur; total_distance yeni konuma göre
## (current_lap - 1) * L + konum olarak yeniden hesaplanır, böylece start çizgisi geçişi turu düzgün tamamlar.
func prepare_red_flag_restart(grid_dist: float, grid_lat: float, new_compound: int) -> void:
	var length: float = spline.get_total_length()
	var wrapped: float = spline.wrap_distance(grid_dist)
	var lap_base: float = float(current_lap - 1) * length
	# Grid start çizgisinin hemen arkasındaysa (pistin sonu), bu tur o çizgide tamamlanır.
	total_distance = lap_base + wrapped
	if total_distance >= float(current_lap) * length:
		total_distance = float(current_lap) * length - 0.5
	distance_on_track = spline.wrap_distance(total_distance)
	lateral_pos = clampf(grid_lat, -1.0, 1.0)
	lateral_velocity = 0.0
	_reset_turn_physics()
	current_speed = 0.0
	is_overtake_mode = false
	overtake_timer = 0.0
	overtake_charge = 0.0
	overtake_cooldown = 0.0
	pit_state = PitState.ON_TRACK
	pit_blend = 0.0
	pit_requested = false
	pit_stopped_this_pass = false
	clear_safety_car_target()
	flag_speed_cap_mult = 1.0
	overtaking_allowed = true
	drs_allowed = true
	_lap_time_invalid = true
	if tire_wear_enabled and new_compound >= 0:
		# Kırmızı bayrakta ücretsiz lastik değişimi; 2 hamur kuralına sayılır, pit sayılmaz.
		if new_compound != tire_compound or tire_health < 100.0:
			simulate_instant_pit(new_compound, false)
	_relative_order.clear()
	var keep: int = maxi(int(floor((total_distance + TIMING_OFFSET) / TIMING_SPACING)), 0)
	if _timing.size() > keep:
		_timing.resize(keep)
	_record_timing()
	_update_transform()


# ==============================================================================
# STATLAR (Aşama 6 — parça fizik çarpanları)
# ==============================================================================
## base_stats içindeki PartManager çarpanlarını güvenlik sınırlarıyla fizik değişkenlerine aktarır.
## Eksik anahtar nötr kabul edilir (AI / eski stat sözlükleri).
func _refresh_stat_multipliers() -> void:
	_part_top_mult = _read_part_value("top_speed_mult", 1.0)
	_part_accel_mult = _read_part_value("accel_mult", 1.0)
	_part_corner_mult = _read_part_value("corner_grip_mult", 1.0)
	_part_late_braking = _read_part_value("late_braking_bonus", 0.0)
	_part_agility_mult = _read_part_value("lateral_agility_mult", 1.0)
	_part_ers_duration_mult = _read_part_value("ers_duration_mult", 1.0)
	_part_ers_power_mult = _read_part_value("ers_power_mult", 1.0)
	_part_ers_cooldown_mult = _read_part_value("ers_cooldown_mult", 1.0)
	_part_slip_mult = _read_part_value("slipstream_mult", 1.0)
	_part_contact_loss_mult = _read_part_value("contact_loss_mult", 1.0)
	_part_tire_wear_mult = _read_part_value("tire_wear_mult", 1.0)
	_part_kerb_loss_mult = _read_part_value("kerb_loss_mult", 1.0)
	_apply_driver_passives()


func _read_part_value(key: String, neutral: float) -> float:
	var value: float = float(base_stats.get(key, neutral))
	var limits: Array = PART_LIMITS.get(key, [neutral, neutral])
	return clampf(value, float(limits[0]), float(limits[1]))


## O anki parça fizik çarpanları (HUD / test / hata ayıklama).
func get_part_multipliers() -> Dictionary:
	return {
		"top_speed_mult": _part_top_mult,
		"accel_mult": _part_accel_mult,
		"corner_grip_mult": _part_corner_mult,
		"late_braking_bonus": _part_late_braking,
		"lateral_agility_mult": _part_agility_mult,
		"ers_duration_mult": _part_ers_duration_mult,
		"ers_power_mult": _part_ers_power_mult,
		"ers_cooldown_mult": _part_ers_cooldown_mult,
		"slipstream_mult": _part_slip_mult,
		"contact_loss_mult": _part_contact_loss_mult,
		"tire_wear_mult": _part_tire_wear_mult,
		"kerb_loss_mult": _part_kerb_loss_mult,
	}


# ==============================================================================
# PİST KALİBRASYONU (her pist için bir kez, tüm araçlarca paylaşılır)
# ==============================================================================
## Seviye 1 referans aracın pistin hedef tur süresini tutturacağı aero katsayısını bulur.
## Dönen: {grip (mekanik), aero, top_speed (m/sn), corner_speeds (PackedFloat32Array,
##         azami hızla sınırsız), simulated_lap_time, target_lap_time}
static func get_track_calibration(track_spline: TrackSpline, data: Dictionary) -> Dictionary:
	var track_key: String = "%s_%d_%.3f" % [String(data.get("id", "track")), track_spline.get_sample_count(), TrackSpline.corner_tension]
	if _calibration_cache.has(track_key):
		return _calibration_cache[track_key]

	var kappas: PackedFloat32Array = track_spline.get_kappa_samples()
	var spacing: float = track_spline.get_sample_spacing()
	var target_time: float = clampf(float(data.get("target_lap_time_sec", 75.0)), 60.0, 90.0)
	var top: float = BASE_TOP_SPEED_KMH / 3.6
	var grip: float = MECHANICAL_GRIP
	var aero: float = 0.0

	if _simulate_lap(kappas, spacing, top, grip, 0.0) <= target_time:
		# Aero olmadan bile hızlı (dar, yavaş pist): mekanik tutuşu düşür.
		grip = _solve_mechanical_grip(kappas, spacing, top, target_time)
		if _simulate_lap(kappas, spacing, top, GRIP_MIN, 0.0) < target_time:
			grip = GRIP_MIN
			top = _solve_top_speed(kappas, spacing, grip, 0.0, target_time, MIN_TOP_SPEED_KMH / 3.6, BASE_TOP_SPEED_KMH / 3.6)
	elif _simulate_lap(kappas, spacing, top, grip, AERO_MAX) > target_time:
		# Tutuş yetmiyor: azami hızı gerçekçi sınır içinde artır.
		aero = AERO_MAX
		top = _solve_top_speed(kappas, spacing, grip, aero, target_time, BASE_TOP_SPEED_KMH / 3.6, MAX_TOP_SPEED_KMH / 3.6)
	else:
		aero = _solve_aero(kappas, spacing, top, grip, target_time)

	var corner_speeds: PackedFloat32Array = PackedFloat32Array()
	corner_speeds.resize(kappas.size())
	for i: int in range(kappas.size()):
		corner_speeds[i] = _corner_speed(kappas[i], grip, aero)

	var result: Dictionary = {
		"grip": grip,
		"aero": aero,
		"top_speed": top,
		"corner_speeds": corner_speeds,
		"simulated_lap_time": _simulate_lap(kappas, spacing, top, grip, aero),
		"target_lap_time": target_time,
	}
	_calibration_cache[track_key] = result
	return result


## v² = a_mek · R / (1 - aero · R). aero · R >= 0.98 ise viraj tam gaz alınır.
static func _corner_speed(kappa: float, grip: float, aero: float) -> float:
	var radius: float = 1.0 / maxf(kappa, 0.000001)
	var denominator: float = 1.0 - aero * radius
	if denominator <= 0.02:
		return FLAT_OUT_SPEED
	return maxf(sqrt(grip * radius / denominator), MIN_CORNER_SPEED)


static func _solve_aero(kappas: PackedFloat32Array, spacing: float, top: float, grip: float, target_time: float) -> float:
	var low: float = 0.0
	var high: float = AERO_MAX
	for _i: int in range(30):
		var mid: float = (low + high) * 0.5
		if _simulate_lap(kappas, spacing, top, grip, mid) > target_time:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


static func _solve_mechanical_grip(kappas: PackedFloat32Array, spacing: float, top: float, target_time: float) -> float:
	var low: float = GRIP_MIN
	var high: float = MECHANICAL_GRIP
	for _i: int in range(28):
		var mid: float = (low + high) * 0.5
		if _simulate_lap(kappas, spacing, top, mid, 0.0) > target_time:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


static func _solve_top_speed(kappas: PackedFloat32Array, spacing: float, grip: float, aero: float, target_time: float, low_speed: float, high_speed: float) -> float:
	var low: float = low_speed
	var high: float = high_speed
	for _i: int in range(24):
		var mid: float = (low + high) * 0.5
		if _simulate_lap(kappas, spacing, mid, grip, aero) > target_time:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


## Uçan tur simülasyonu: viraj limiti + ileri (ivme) + geri (fren) geçişleri.
static func _simulate_lap(kappas: PackedFloat32Array, spacing: float, top: float, grip: float, aero: float) -> float:
	var count: int = kappas.size()
	if count < 3:
		return 0.0
	var speeds: PackedFloat32Array = PackedFloat32Array()
	speeds.resize(count)
	for i: int in range(count):
		speeds[i] = minf(_corner_speed(kappas[i], grip, aero), top)
	for _pass: int in range(2):
		for i: int in range(count):
			var j: int = (i + 1) % count
			var v: float = speeds[i]
			var reachable: float = sqrt(v * v + 2.0 * _accel_at(v, top, BASE_LAUNCH_ACCEL) * spacing)
			if reachable < speeds[j]:
				speeds[j] = reachable
	for _pass: int in range(2):
		for i: int in range(count - 1, -1, -1):
			var j: int = (i + 1) % count
			var v_next: float = speeds[j]
			# turn-physics: viraj içinde fren, lastiğin yanal yüküyle sınırlı (sürtünme çemberi) — CarPhysics ile aynı kural,
			# böylece kalibre tutuş, oyundaki otomatik pilotun gerçekten tutturacağı tur süresini verir.
			var usage: float = clampf(v_next * v_next * kappas[i] / maxf(grip + aero * v_next * v_next, 0.1), 0.0, 1.0)
			var brake: float = BASE_BRAKE_DECEL * maxf(sqrt(1.0 - usage * usage), CarPhysics.get_shared().combined_brake_floor)
			var allowed: float = sqrt(v_next * v_next + 2.0 * brake * spacing)
			if allowed < speeds[i]:
				speeds[i] = allowed
	var time: float = 0.0
	for i: int in range(count):
		var avg: float = (speeds[i] + speeds[(i + 1) % count]) * 0.5
		time += spacing / maxf(avg, 1.0)
	return time


# ==============================================================================
# ÖĞRETİCİ: park etme + durum kaydetme / geri sarma
# ==============================================================================
## Aracı pistten kaldırır (görünmez, fizik yok) ya da geri koyar.
func set_tutorial_parked(parked: bool) -> void:
	tutorial_parked = parked
	visible = not parked
	if parked:
		current_speed = 0.0
		lateral_velocity = 0.0
		is_overtake_mode = false
		overtake_charge = 0.0


## Geri sarma noktası: konum, hız, tur ve zamanlama.
func capture_state() -> Dictionary:
	return {
		"distance_on_track": distance_on_track,
		"total_distance": total_distance,
		"current_lap": current_lap,
		"current_lap_time": current_lap_time,
		"lateral_pos": lateral_pos,
		"current_speed": current_speed,
		"race_clock": race_clock,
		"overtakes_made": overtakes_made,
	}


## Kaydedilen noktaya ışınlar; kayma, savrulma, direksiyon ve Overtake durumu sıfırlanır.
func restore_state(state: Dictionary) -> void:
	distance_on_track = float(state.get("distance_on_track", distance_on_track))
	total_distance = float(state.get("total_distance", total_distance))
	current_lap = int(state.get("current_lap", current_lap))
	current_lap_time = float(state.get("current_lap_time", current_lap_time))
	lateral_pos = float(state.get("lateral_pos", lateral_pos))
	current_speed = float(state.get("current_speed", current_speed))
	race_clock = float(state.get("race_clock", race_clock))
	overtakes_made = int(state.get("overtakes_made", overtakes_made))
	lateral_velocity = 0.0
	_manual_steer = 0.0
	_contact_timer = 0.0
	is_in_contact = false
	is_overtake_mode = false
	overtake_timer = 0.0
	overtake_charge = 0.0
	_relative_order.clear()
	_lap_time_invalid = true
	oversteer.reset()
	_reset_turn_physics()
	_update_transform(true)


## Yumuşak klavye direksiyonu: tuş basılı kalma süresi (sn) → direksiyon büyüklüğü (0..1).
static func keyboard_soft_curve(hold: float) -> float:
	if hold < KEY_SOFT_T0:
		return KEY_SOFT_START * hold / KEY_SOFT_T0
	return minf(KEY_SOFT_START + (1.0 - KEY_SOFT_START) * (hold - KEY_SOFT_T0) / maxf(key_soft_full - KEY_SOFT_T0, 0.01), 1.0)


## Yerel ideal yol: manuel oyuncu (direksiyon planı yok) için her tick birkaç iterasyon (LocalIdealPath).
func _update_local_ideal() -> void:
	if not physics.local_ideal_path or not physics.heading_model or get_steering_plan() != null or conservative_prediction:
		return
	if local_ideal == null:
		local_ideal = LocalIdealPath.new()
		local_ideal.setup(RacingLine.get_for(spline), get_usable_half_width())
	var slope: float = lateral_velocity / maxf(current_speed, 5.0)
	local_ideal.update(distance_on_track, lateral_pos * get_usable_half_width(), slope, side_block_left, side_block_right)


## GP: anlık lastik aşınma oranı (sağlık % / tur) — parça × kart × pilot çarpanı, Atak'ta ×ATTACK_TIRE_WEAR
## (bordür ×KERB_WEAR_FACTOR ayrıca, anlık değildir). GP dışında 0.
func get_tire_wear_rate_per_lap() -> float:
	if not tire_wear_enabled:
		return 0.0
	var rate: float = (100.0 / maxf(_tire_base_life, 1.0)) * get_tire_wear_multiplier()
	if attack_active:
		rate *= ATTACK_TIRE_WEAR
	return rate


## Yumuşak hız sınırı (m/sn → m/sn): 360 km/s'ye kadar aynen; 360–380 fazlanın %50'si; 380 üstü %25'i; en fazla 400.
static func soft_speed_cap(speed_mps: float) -> float:
	var kmh: float = speed_mps * 3.6
	if kmh <= SOFT_CAP_START_KMH:
		return speed_mps
	var over: float = kmh - SOFT_CAP_START_KMH
	var mid_span: float = (SOFT_CAP_MID_KMH - SOFT_CAP_START_KMH) * 2.0   # 360→380'e ulaşmak için ham 40 km/s
	var out: float
	if over <= mid_span:
		out = SOFT_CAP_START_KMH + over * 0.5
	else:
		out = SOFT_CAP_MID_KMH + (over - mid_span) * 0.25
	return minf(out, SOFT_CAP_HARD_KMH) / 3.6

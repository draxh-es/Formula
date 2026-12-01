class_name CarPhysics
extends Resource
## F1 AutoRace PC — Dönüş fiziği, yüzeyler ve otomatik gaz/fren (turn-physics).
##
## Tüm araç fiziği burada toplanır; durum (hız, konum...) F1Car'da tutulur, bu sınıf durumsuzdur
## ve tüm araçlarca paylaşılır (CarPhysics.get_shared()). Katsayılar @export: ayar için
## res://resources/car_physics_default.tres dosyasını Inspector'da aç.
##
## DETERMİNİZM (ileride online): yalnızca _physics_process içinde sabit tick ile çağrılır,
## rastgelelik yok, sonuç yalnızca araç durumu + kontrol girdisine bağlıdır. Görsel efektler
## (titreşim, kıvılcım) fiziği okumaz/yazmaz; yalnızca F1Car sinyallerini dinler.
##
## KOORDİNAT: lateral_pos normalize (0 = pist ortası, ±1 = asfalt sınırı, sağ = +).
## Metre karşılığı lateral_pos · usable (TrackSpline.get_usable_half_width()).
##
## TEMEL FORMÜLLER
##   Yay yarıçapı (üç noktadan çember):  R = |AB|·|BC|·|CA| / (4 · Alan)  →  κ = 1/R
##   Etkin sürtünme:  mu_etkin = yüzey_tutuşu · viraj_çarpanı² · (mu_mekanik + aero · v² / g)
##       mu_mekanik = pist kalibrasyonunun mekanik tutuşu / g, aero = yere basma katsayısı (1/m).
##       aero · v² terimi hızla artan yere basma kuvvetidir (F1'de hızlı virajlar bu yüzden hızlıdır).
##   Viraj limit hızı:  v_limit = sqrt(mu_etkin · g · R)
##       mu_etkin hıza bağlı olduğu için kapalı çözüm:  v² = k·a_mek / (κ - k·aero),  k = yüzey · çarpan²
##   Fren zarfı:  v_izinli = sqrt(v_limit² + 2 · a_fren · mesafe)   (o noktaya frenle inilebilecek hız)
##   Understeer:  fazla = v² / R - mu_etkin · g   (> 0 ise lastikler yayı taşıyamaz → araç dışa kayar)

enum Surface { ASPHALT, KERB, GRASS }

const DEFAULT_RESOURCE_PATH: String = "res://resources/car_physics_default.tres"
const SURFACE_NAMES: Array[String] = ["Asfalt", "Kerb", "Çim"]

static var _shared: CarPhysics = null

# ==============================================================================
# AYARLAR (@export)
# ==============================================================================
@export_group("Tutuş ve Yüzeyler")
## Yer çekimi ivmesi (m/sn²). mu (boyutsuz) ↔ ivme (m/sn²) dönüşümü.
@export var gravity: float = 9.81
## Asfalt tutuş çarpanı (tam tutuş).
@export var grip_asphalt: float = 1.0
## Kerb tutuş çarpanı (~%85).
@export var grip_kerb: float = 0.85
## Çim tutuş çarpanı (~%40).
@export var grip_grass: float = 0.40
## |lat| bu değere kadar asfalt. Kerb bandı bunun dışında, pist verisindeki kerb genişliği kadar.
## Görsel kerb ile uyum için 1.0 önerilir.
@export var asphalt_limit: float = 1.0
## Kerb üzerinde sabit hız kaybı (m/sn²). Kart / parça / pilot kerb çarpanlarıyla ölçeklenir.
@export var kerb_drag: float = 1.2
## Çimde hızın hızla düştüğü hedef değer (m/sn, 25 m/sn = 90 km/s).
@export var grass_speed: float = 25.0
## Çim sürüklenmesi: kayıp = (v - grass_speed) · oran  [1/sn]. Büyük = hız daha çabuk düşer.
@export var grass_drag_rate: float = 1.6
## Çimde motorun iletebildiği çekiş oranı (tekerler patinaj yapar).
@export var grass_traction: float = 0.35
## Çimde yatay kontrol (direksiyon ivmesi ve azami yatay hız) çarpanı.
@export var grass_lateral_control: float = 0.45
## Bariyere / pit duvarına sürtünürken hız kaybı (m/sn²).
@export var barrier_scrape_decel: float = 6.0

@export_group("Yay Yarıçapı")
## Yarıçap hesabındaki üç nokta arası mesafe ve ileri tahmin adımı (m).
@export var arc_step: float = 6.0
## Bu yarıçaptan büyük yaylar düz kabul edilir (m).
@export var max_radius: float = 3000.0
## En yavaş firkete hızı (m/sn, pist kalibrasyonuyla aynı: 22 m/sn ≈ 79 km/s). Lastik bu hızın
## altında her yayı taşır (arcade sınırı); yüzey tutuşunun kareköküyle ölçeklenir.
@export var min_corner_speed: float = 22.0
## Anlık yol eğriliği yumuşatma zaman sabiti (sn). Tick'ten tick'e titremeyi alır.
@export var curvature_smoothing_time: float = 0.06
## Gerçek yol eğriliği süzgeci (sn): lastik yanal kuvveti anında değil gecikmeyle kurar (gevşeme boyu).
@export var actual_curvature_smoothing: float = 0.06

@export_group("Otomatik Gaz / Fren")
## Temel fren ivmesi (m/sn², ~4.2 g). Pilot / parça / kart / lastik çarpanları F1Car'da uygulanır.
@export var brake_decel: float = 41.0
## İleri tahmin mesafesi (m). Bu mesafedeki en kısıtlayıcı viraj için önceden frenlenir.
@export var lookahead_distance: float = 180.0
## Tahminde oyuncunun o anki direksiyon girdisini sürdüreceği varsayılan süre (sn); sonra bırakır.
## "Hedef ofset" = bu sürenin sonunda aracın duracağı yatay konum.
@export var steer_hold_time: float = 0.4
## AI: tahmin bu mesafe içinde (m) direksiyon tahmininden AI'ın planladığı çizgiye geçer.
@export var plan_blend_distance: float = 20.0
## Plan izleyen araç (AI / oto çizgi) tahmini: true = planlanan çizgi + sönen sapma; false = eski (direksiyonu sürdür + harmanla).
@export var plan_error_decay: bool = true
## Başlangıç sapmasının söndüğü en kısa mesafe (m); hızla uzar (0.7 sn yol), yumuşak (smoothstep) sönüm.
@export var plan_error_distance: float = 30.0
## Bu sapmadan (m) uzaktaki araç (sollama manevrası, trafik) eski temkinli tahmine döner.
@export var plan_error_max: float = 1.2
## Bu plan kaymasından (normalize) büyükse (sollama / savunma) eski temkinli tahmin.
@export var plan_offset_max: float = 0.1
## Otomatik pilot limit hızın bu oranını hedefler (manuel oyuncu). 0.97 → 0.98 (2026-11-28). AI: min(corner_margin, bu)
## → Elit 0.97 değişmez; oto çizgi 0.94; Atak F1Car.ATTACK_MARGIN 1.02.
@export var target_margin: float = 0.98
## Fren zarfında kullanılan fren oranı (sürtünme çemberi ayrıca hesaba katılır; < 1 ek güvenlik payı).
@export var envelope_brake_factor: float = 1.0
## Otomatik hedef hız bunun altına inmez (m/sn).
@export var min_target_speed: float = 10.0
## Azami hızın üstündeyken (hava koridoru / DRS bitince) süzülme yavaşlaması (m/sn²).
@export var coast_decel: float = 3.5
## Virajda fren gücü: lastiğin yanal yükü arttıkça fren için kalan tutuş azalır
## (sürtünme çemberi: fren = a_fren · sqrt(1 - kullanım²)). Tam yükte bile en az bu oran kalır.
@export var combined_brake_floor: float = 0.3
## "Yavaşla" tuşunun fren oranı (yalnızca düzlükte).
@export var manual_slow_brake: float = 0.45
## Bu normalize eğrilikten düşük yerler "düzlük" sayılır ("Yavaşla" tuşu çalışır).
@export var straight_curvature_max: float = 0.10
## Düzlük kontrolü için ayrıca bu kadar ilerisi de düz olmalı (m).
@export var straight_check_distance: float = 40.0

@export_group("Understeer (Dışa Kayma)")
## Dışa kayma ivmesi = fazla · kazanç. 1.0 = yalnızca taşınamayan yanal ivme; > 1 kayan ön lastiğin
## aracı ayrıca dışa ittiğini (kötü çizgi kararı → kerb / çim) temsil eder.
@export var understeer_gain: float = 1.3
## Kayma sırasında sürtünme hız kaybı = fazla · katsayı (m/sn²). 0.5: limiti zorlamak bedava olmasın (2026-11-28, 0.08 idi).
@export var understeer_scrub: float = 0.5
## Kayma bitince toparlanma: kalan boş tutuşun bu oranı kayma hızını sıfırlamaya harcanır.
@export var slide_recovery_gain: float = 0.4
## Kayma sırasında (|kayma hızı| > slide_threshold) lastik tutuş çarpanı (kayma sürtünmesi).
@export var slide_grip_factor: float = 0.8
## Bu dışa kayma hızından (m/sn) itibaren lastik "kayıyor" sayılır.
@export var slide_threshold: float = 0.5
## Kayma toparlanmasının alt sınırı (m/sn²).
@export var slide_recovery_min: float = 3.5
## Azami dışa kayma hızı (m/sn).
@export var max_slide_speed: float = 10.0

@export_group("Yatay Hareket")
## Düşük hızdaki azami yatay hız (m/sn).
@export var lateral_speed_low: float = 3.2
## Tepe azami yatay hız (m/sn) — lateral_peak_speed hızında.
@export var lateral_speed_peak: float = 8.5
## Azami yatay hızın tepe yaptığı araç hızı (m/sn).
@export var lateral_peak_speed: float = 45.0
## Çok yüksek hızda azami yatay hız (m/sn) — direksiyon daha hassas / kısıtlı.
@export var lateral_speed_at_top: float = 6.8
## lateral_speed_at_top değerine ulaşılan araç hızı (m/sn).
@export var lateral_top_ref_speed: float = 90.0
## Direksiyon yatay ivmesi (m/sn²) — anında ışınlanma yok.
@export var lateral_accel: float = 24.0
## Tuş bırakılınca yatay hızın sönme ivmesi (m/sn²).
@export var lateral_release_decel: float = 30.0

@export_group("Yön Modeli (A/D döndürür)")
## true: direksiyon yanal ivme (dönüş) verir, yanal hız birikir (yarış çizgisi çizilebilir). false: eski kayma modeli.
@export var heading_model: bool = true
## Pist yönüne göre en büyük burun açısı (rad, ~20°): yanal hız üst sınırı v · sin(max_heading).
@export var max_heading: float = 0.35
## En küçük dönüş yarıçapı (m): düşük hızda direksiyon kilidi (yanal ivme ≤ v² / R).
@export var min_turn_radius: float = 9.0
## Direksiyon yardımı: A/D bırakınca yanal hızın sönme ivmesi (m/sn²) — yön modelinde daha yumuşak.
@export var heading_release_decel: float = 20.0
## Otomatik pilot tahmini (yalnız manuel oyuncu): ulaşılabilir en iyi yol (konumdan yarış çizgisine direksiyon sınırlarıyla). false: eski tahmin.
@export var reachable_prediction: bool = true
## Tahmindeki sürücünün dönüş ivmesi payı (gerçek sürücü tam kırmaz) ve bakış süresi (sn).
@export var reach_accel_share: float = 0.8
@export var reach_preview_time: float = 0.45
## Ulaşılabilir tahmin yalnız araç yarış çizgisine bu kadar (m) yakınken kullanılır.
@export var reach_error_max: float = 1.2
## Manuel oyuncu: tahmini yol = aracın bulunduğu noktadan yerel ideal yol (LocalIdealPath). false: ulaşılabilir / eski tahmin.
@export var local_ideal_path: bool = true
## Yan yana araç kısıtının geçerli olduğu ileri mesafe (m).
@export var side_block_window: float = 45.0
@export_group("Yatay Sürtünme (Scrub)")
## Yatay hareket lastikleri yana sürter (scrub): boyuna yavaşlatıcı ivme = k · v_yatay²  (m/sn²).
## v_yatay, aracın GERÇEK yatay hızıdır: (lat - önceki_lat) · yarı_genişlik / dt (understeer kayması hariç;
## kaymanın kendi kaybı understeer_scrub). Gaz ve fren ivmesinden ayrı, onlara eklenen bir sürtünme terimidir.
## Düzlükteki k (k_düzlük).
@export var scrub_k_straight: float = 0.04
## Virajdaki k (k_viraj > k_düzlük): yanal yükteki lastik yana sürtünmeye daha çok hız kaybeder.
@export var scrub_k_corner: float = 0.07
## Pist merkez yarıçapı bu değerden büyükse düzlük sayılır (m).
@export var scrub_straight_radius: float = 1000.0
## Pist merkez yarıçapı bu değerden küçükse k_viraj tamamen devrede (m). Arası eğrilikte (1/R) doğrusal geçiş.
@export var scrub_corner_radius: float = 250.0
## Geçici hız tavanı: tavan = hedef · (1 - c · max(|v_yatay| - ölü_bölge, 0)). Otomatik gaz bu tavanı
## hedefler; yatay hareket sürdükçe kaybı gazla geri dolduramaz (c, 1/(m/sn)).
@export var scrub_cap_c: float = 0.006
## Bu yatay hızın altındaki küçük düzeltmeler tavanı düşürmez (m/sn). Sürtünme terimi yine işler.
@export var scrub_cap_deadzone: float = 1.0
## Tavan hedef hızın bu oranının altına inmez.
@export var scrub_cap_floor: float = 0.85

@export_group("Hata Ayıklama")
## Oyuncu aracında yatay sürtünme debug göstergesi (yatay hız, tick kaybı, hedef, tavan, gerçek hız).
@export var debug_scrub_overlay: bool = false

## Yol eğriliği analitik hesap (ofset + yanal hareket). false: eski ham çember farkı (karşılaştırma için).
static var analytic_offset_curvature: bool = true


## Paylaşılan ayar nesnesi (.tres varsa oradan, yoksa varsayılanlar).
static func get_shared() -> CarPhysics:
	if _shared == null:
		if ResourceLoader.exists(DEFAULT_RESOURCE_PATH):
			_shared = load(DEFAULT_RESOURCE_PATH) as CarPhysics
		if _shared == null:
			_shared = CarPhysics.new()
	return _shared


# ==============================================================================
# YÜZEY
# ==============================================================================
## Yatay konuma göre yüzey. abs_lat = |lateral_pos|, kerb_width = o noktadaki kerb bandı (yoksa 0).
##   |lat| <= 1.0 asfalt  •  1.0 .. 1.0 + kerb_width kerb  •  ötesi çim
func detect_surface(abs_lat: float, kerb_width: float) -> int:
	if abs_lat <= asphalt_limit:
		return Surface.ASPHALT
	if kerb_width > 0.0 and abs_lat <= asphalt_limit + kerb_width:
		return Surface.KERB
	return Surface.GRASS


func get_surface_grip(surface: int) -> float:
	match surface:
		Surface.KERB:
			return grip_kerb
		Surface.GRASS:
			return grip_grass
	return grip_asphalt


## Pist üzerindeki bir noktanın yüzeyi (mesafe + metre ofset).
func surface_at(spline: TrackSpline, dist: float, lateral_norm: float) -> int:
	var side: float = 1.0 if lateral_norm >= 0.0 else -1.0
	return detect_surface(absf(lateral_norm), spline.get_kerb_width_at(dist, side))


## Titreşim sinyali yoğunluğu (görsel/kamera için; fizik kullanmaz).
func rumble_intensity(surface: int, speed: float) -> float:
	if speed < 5.0:
		return 0.0
	match surface:
		Surface.KERB:
			return clampf(speed / 45.0, 0.35, 1.0)
		Surface.GRASS:
			return clampf(speed / 25.0, 0.6, 1.0) * 1.6
	return 0.0


# ==============================================================================
# YAY YARIÇAPI VE LİMİT HIZ
# ==============================================================================
## Üç noktadan geçen çemberin işaretli eğriliği κ = 1/R (yukarıdan bakışta sola dönüş = +).
## Alan formülü: 2·Alan = |(B-A) × (C-A)|  ⇒  κ = 4·Alan / (|AB|·|BC|·|CA|) = 2·çapraz / (çarpım).
static func circle_curvature(a: Vector3, b: Vector3, c: Vector3) -> float:
	var abx: float = b.x - a.x
	var abz: float = b.z - a.z
	var acx: float = c.x - a.x
	var acz: float = c.z - a.z
	var bcx: float = c.x - b.x
	var bcz: float = c.z - b.z
	# (B-A) × (C-A) çarpımının Y bileşeni: > 0 ise yol sola (UP ekseni etrafında pozitif) döner.
	var cross: float = abz * acx - abx * acz
	var product: float = sqrt((abx * abx + abz * abz) * (acx * acx + acz * acz) * (bcx * bcx + bcz * bcz))
	if product < 0.000001:
		return 0.0
	return 2.0 * cross / product


## mu_etkin = yüzey · çarpan² · (mu_mekanik + aero · v² / g). Boyutsuz (1.0 ≈ 1 g yanal tutuş).
func get_effective_mu(speed: float, surface_grip: float, corner_scale: float, mech_grip: float, aero: float) -> float:
	var mu_mech: float = mech_grip / gravity
	return surface_grip * corner_scale * corner_scale * (mu_mech + aero * speed * speed / gravity)


## Lastiklerin taşıyabildiği azami yanal ivme (m/sn²) = mu_etkin · g.
func max_lateral_accel(speed: float, surface_grip: float, corner_scale: float, mech_grip: float, aero: float) -> float:
	return get_effective_mu(speed, surface_grip, corner_scale, mech_grip, aero) * gravity


## v_limit = sqrt(mu_etkin · g · R). mu_etkin hıza bağlı (aero), bu yüzden v² · κ = a_max(v) çözülür:
##   v² · κ = k · (a_mek + aero · v²)   ⇒   v² = k · a_mek / (κ - k · aero),   k = yüzey · çarpan²
## Payda ~0 ise yere basma kuvveti her hızda yeter: viraj tam gaz (INF).
func limit_speed(curvature: float, surface_grip: float, corner_scale: float, mech_grip: float, aero: float) -> float:
	var kappa: float = absf(curvature)
	if kappa < 1.0 / max_radius:
		return INF
	var k: float = surface_grip * corner_scale * corner_scale
	var denominator: float = kappa - k * aero
	if denominator <= kappa * 0.02:
		return INF
	return maxf(sqrt(k * mech_grip / denominator), min_corner_speed * sqrt(surface_grip))


# ==============================================================================
# OTOMATİK GAZ / FREN — HEDEF HIZ
# ==============================================================================
## İleriye tahmin + fren zarfı. Döndürür: hedef hız (m/sn, en fazla top).
## Yan etki: car.path_curvature (anlık yay, yumuşatılmış) ve car.corner_limit_speed güncellenir.
##
## 1) Tahmini yol: araç şu anki direksiyon girdisini steer_hold_time boyunca sürdürür, sonra bırakır.
##    Yatay hareket fizikteki aynı ivme / sönme kurallarıyla, her arc_step metrede bir hesaplanır.
##    Böylece "hedef ofset" (tuş bırakılınca duracağı yer) ve oraya geçiş eğrisi tahmine girer.
## 2) Her tahmin noktasında yay eğriliği:
##       κ_yol = κ_pist(merkez, kalibre) + [ çember(aracın 3 noktası) - çember(merkez çizginin 3 noktası) ]
##    Köşeli parantez yatay ofsetin ve yatay hareketin yaya etkisidir (üç noktadan çember, R = abc / 4·Alan).
##    Merkez çizginin kendi eğriliği pist kalibrasyonundaki yumuşatılmış değerden gelir; böylece pist
##    ortasından giden araç kalibre tur süresini tutturur, spline'ın küçük köşe titreşimleri iki
##    çemberde aynı olduğundan birbirini götürür. Dış-iç-dış çizgi κ_yol'u küçültür → daha yüksek limit.
## 3) Noktanın yüzey tutuşu → v_limit; geriye doğru fren zarfı (sürtünme çemberli) → hedef hız.
## İlk yay (mesafe 0) aracın ŞU AN çizdiği yaydır: oyuncu aniden içe kırarsa limit birden düşer,
## fren buna yetişemezse araç dışa kayar (understeer).
func compute_target_speed(car: F1Car, corner_scale: float, mech_grip: float, aero: float, decel: float, top: float, dt: float) -> float:
	var spline: TrackSpline = car.spline
	var usable: float = car.get_usable_half_width()
	var d0: float = car.distance_on_track
	var speed: float = maxf(car.current_speed, min_target_speed)
	var n: float = car.lateral_pos * usable
	var lat_v: float = car.lateral_velocity
	var steer: float = car.controls.steer
	var agility: float = car.get_agility_mult()
	var control: float = grass_lateral_control if car.surface == Surface.GRASS else 1.0
	var max_lat: float = max_lateral_speed(car.current_speed) * agility * control
	var accel: float = lateral_accel * agility * control
	var release: float = (heading_release_decel if heading_model else lateral_release_decel) * agility * control
	var limit_pos: float = spline.get_track_limit_lateral(d0, 1.0) * usable
	var limit_neg: float = -spline.get_track_limit_lateral(d0, -1.0) * usable
	var steering: bool = absf(steer) > 0.02
	# Direksiyon planı: AI kendi planı, oyuncu otomatik yarış çizgisindeyken çizgi planı; aksi halde null.
	var plan: F1AIDriver = null
	if car.get_steering_plan() != null:
		plan = car.get_steering_plan()

	var step: float = arc_step
	var count: int = maxi(2, int(ceil(lookahead_distance / step)))
	# Zaman adımı: bir arc_step yolu kaç saniyede alınır; yatay hareket alt adımlarla entegre edilir.
	var step_time: float = step / speed
	var substeps: int = clampi(int(ceil(step_time / 0.05)), 1, 8)
	var h: float = step_time / float(substeps)
	var centers: PackedVector3Array = PackedVector3Array()
	var rights: PackedVector3Array = PackedVector3Array()
	centers.resize(count + 2)
	rights.resize(count + 2)
	spline.get_fine_frame(d0, centers, rights, 0)

	# Limit payı: oyuncu target_margin; AI pilot seviyesine göre (Profesyonel daha temkinli, İmmortal Atak).
	var margin: float = car.get_target_margin()
	var brake_env: float = decel * envelope_brake_factor * car.get_attack_brake_mult()
	# Ne kadar ileri bakılmalı: kabaca şimdiki hız + 15 m/sn'den, sürtünme çemberinin bıraktığı
	# ortalama frenle (~%60) durulabilecek mesafe. Daha ötesi bu tick'in hedefini değiştiremez.
	var reach_speed: float = minf(top, car.current_speed + 15.0)
	var reach_distance: float = reach_speed * reach_speed / (2.0 * brake_env * 0.6)

	# Ulaşılabilir en iyi yol: araç şu anki konum + yanal hızından yarış çizgisine, direksiyonun izin verdiği hızla
	# (dönüş ivmesi + yön açısı sınırı) gider; yan yana araç varsa onun içinden geçemez.
	# Yalnızca MANUEL oyuncu (AI / oto çizgi kendi planını yakından izler). Oyuncu çizgiden UZAKLAŞAN direksiyon
	# tutuyorsa aday yok (ör. içeriden sollama): yalnız direksiyon tahmini.
	# "En iyi yol" = ulaşılabilir yollardan EN HIZLISI: aday varsa iki tahmin yapılır (çizgiye geçiş / mevcut
	# gidişat: direksiyon tut-bırak, bırakınca araç hizalanır ve ofsette kalır) ve hedef hızı yüksek olan seçilir.
	# Dıştan gelen geniş kalarak ya da apex'e yay çizerek daha az frenler; oyuncu ikisinden farklı sürerse
	# lastik gerçek yolu yargılar (understeer).
	var reach_line: RacingLine = null
	var line_candidate: bool = false
	if reachable_prediction and heading_model and plan == null and car.is_player:
		reach_line = RacingLine.get_for(spline)
		var line_now: float = reach_line.get_lat_at(d0 + speed * 0.5) * usable
		# Çizgiden uzaktaki araç için çizgiye geçiş tahmini fazla iyimser (gerçekte sert direksiyon yolu keskinleştirir):
		# yalnız çizgiye yakınken (reach_error_max) aday.
		var line_err: float = absf(reach_line.get_lat_at(d0) * usable - n)
		line_candidate = line_err <= reach_error_max and (not steering or signf(steer) == signf(line_now - n))
	var side_lo: float = maxf(car.side_block_left, limit_neg)
	var side_hi: float = minf(car.side_block_right, limit_pos)
	var reach_accel: float = steer_accel(speed, agility, control) * reach_accel_share
	var reach_cap: float = speed * sin(max_heading) * 0.85

	var plan_err0: float = 0.0
	if plan != null:
		plan_err0 = n - plan.get_planned_lat(d0) * usable
	# Sollama / savunma manevrasındaki araç (kayma değişebilir) eski temkinli tahmini kullanır.
	var use_pe: bool = plan != null and plan_error_decay and absf(plan_err0) <= plan_error_max and absf(plan.get_plan_offset()) < plan_offset_max
	# Yerel ideal yol (manuel oyuncu): aracın bulunduğu noktadan en iyi yol (LocalIdealPath, F1Car her tick günceller).
	# "Her zaman en hızlı yol": çizgiye geçiş adayının yerini alır; mevcut gidişat yalnız daha hızlıysa seçilir.
	# Oyuncu yoldan saparsa sonucu fizik belirler (understeer / savrulma).
	var use_local: bool = local_ideal_path and heading_model and plan == null and car.is_player \
			and car.local_ideal != null and car.local_ideal.is_ready() and not car.conservative_prediction
	if use_local:
		line_candidate = true
	var passes: Array[bool] = [false]
	if line_candidate:
		passes = [true, false]
	var target: float = -1.0
	var follow_line: bool = false
	var lats: PackedFloat32Array = PackedFloat32Array()
	var v_limits: PackedFloat32Array = PackedFloat32Array()
	var last: int = 0
	var kappa_now: float = 0.0
	var corner_limit: float = top
	for pass_follow: bool in passes:
		n = car.lateral_pos * usable
		lat_v = car.lateral_velocity
		var t: float = 0.0
		var settled: bool = false
		var travelled: float = 0.0
		var p_lats: PackedFloat32Array = PackedFloat32Array()
		var p_vlim: PackedFloat32Array = PackedFloat32Array()
		var p_kappas: PackedFloat32Array = PackedFloat32Array()
		var p_grips: PackedFloat32Array = PackedFloat32Array()
		p_lats.resize(count + 2)
		p_vlim.resize(count + 1)
		p_kappas.resize(count + 1)
		p_grips.resize(count + 1)
		p_lats[0] = n
		var p_last: int = 0
		var p_kappa_now: float = 0.0
		var p_corner: float = top

		for k: int in range(1, count + 2):
			if pass_follow and use_local:
				n = car.local_ideal.get_lat_m(d0 + float(k) * step)
			elif pass_follow:
				for _s: int in range(substeps):
					travelled += speed * h
					var aim_d: float = d0 + travelled + speed * reach_preview_time
					var aim: float = reach_line.get_lat_at(aim_d) * usable
					var lo: float = side_lo if travelled < side_block_window else limit_neg
					var hi: float = side_hi if travelled < side_block_window else limit_pos
					if lo < hi:
						aim = clampf(aim, lo, hi)
					var desired: float = clampf((aim - n) / maxf(reach_preview_time, 0.05), -reach_cap, reach_cap)
					lat_v = move_toward(lat_v, desired, reach_accel * h)
					n = clampf(n + lat_v * h, lo if lo < hi else limit_neg, hi if lo < hi else limit_pos)
			# Tahmini yatay hareket (oturduysa ofset sabit, entegrasyon atlanır).
			elif not settled and not (use_pe):
				for _s: int in range(substeps):
					if steering and t < steer_hold_time:
						if heading_model:
							# Yön modeli: direksiyon = yanal ivme; yanal hız yön açısı sınırına kadar birikir.
							var cap_h: float = speed * sin(max_heading)
							lat_v = clampf(lat_v + steer * steer_accel(speed, agility, control) * h, -cap_h, cap_h)
						else:
							lat_v = move_toward(lat_v, steer * max_lat, accel * h)
					else:
						lat_v = move_toward(lat_v, 0.0, release * h)
					n += lat_v * h
					if n > limit_pos:
						n = limit_pos
						lat_v = minf(lat_v, 0.0)
					elif n < limit_neg:
						n = limit_neg
						lat_v = maxf(lat_v, 0.0)
					t += h
				settled = lat_v == 0.0 and (not steering or t >= steer_hold_time)
			spline.get_fine_frame(d0 + float(k) * step, centers, rights, k)
			# AI: tahmin kendi planına (yarış çizgisi) ~plan_blend_distance içinde geçer; oyuncu: direksiyon tahmini.
			var predicted: float = n
			if use_pe:
				# Plan izleyen araç: yol = plan + başlangıç sapması (mesafeyle doğrusal söner). Direksiyonun
				# anlık değerini sürdürmek, çizgiyi izlemek için sürekli dönen araçta yolu olduğundan keskin gösterir.
				var s_dec: float = clampf(float(k) * step / maxf(plan_error_distance, speed * 0.7), 0.0, 1.0)
				var decay: float = 1.0 - s_dec * s_dec * (3.0 - 2.0 * s_dec)
				predicted = clampf(plan.get_planned_lat(d0 + float(k) * step) * usable + plan_err0 * decay, limit_neg, limit_pos)
			elif plan != null:
				var w: float = clampf(float(k) * step / plan_blend_distance, 0.0, 1.0)
				predicted = clampf(lerpf(n, plan.get_planned_lat(d0 + float(k) * step) * usable, w), limit_neg, limit_pos)
			p_lats[k] = predicted
			if k < 2:
				continue

			# j: değerlendirilen yayın orta noktası (j-1, j, j+1).
			var j: int = k - 1
			var dist_j: float = d0 + float(j) * step
			var kappa: float
			if analytic_offset_curvature:
				# Yol eğriliği analitik: merkez (kalibre, yumuşatılmış) eğrilik + ofset + yanal hareket.
				#   ofset: yarıçap R = 1/κc + n (n metre, + sağ; sola dönüşte sağ = dış) → κ = κc / (1 + κc·n)
				#   yanal hareket: n'' (yanal konumun yola göre 2. türevi) yolu döndürür → κ -= n''
				# (Eski yöntem ham spline noktalarının çember farkını eklerdi; ham noktalar viraj tepesinde
				#  yumuşatılmış eğrilikten çok keskin olduğundan iç/dış etkisi ~2 kat abartılıyordu.)
				var kc: float = spline.get_signed_kappa_at(dist_j)
				var offset_kappa: float = kc / maxf(1.0 + kc * p_lats[j], 0.25)
				var n_dd: float = (p_lats[j + 1] - 2.0 * p_lats[j] + p_lats[j - 1]) / (step * step)
				kappa = offset_kappa - n_dd
			else:
				var kappa_path: float = circle_curvature(centers[j - 1] + rights[j - 1] * p_lats[j - 1], centers[j] + rights[j] * p_lats[j], centers[j + 1] + rights[j + 1] * p_lats[j + 1])
				var kappa_center: float = circle_curvature(centers[j - 1], centers[j], centers[j + 1])
				kappa = spline.get_signed_kappa_at(dist_j) + (kappa_path - kappa_center)
			var lat_norm: float = p_lats[j] / usable
			var grip: float = grip_asphalt
			if absf(lat_norm) > asphalt_limit:
				grip = get_surface_grip(surface_at(spline, dist_j, lat_norm))
			var v_limit: float = minf(limit_speed(kappa, grip, corner_scale, mech_grip, aero) * margin, top)
			if j == 1:
				p_kappa_now = kappa
				p_corner = v_limit
			p_vlim[j] = v_limit
			p_kappas[j] = absf(kappa)
			p_grips[j] = grip
			p_last = j
			if float(j - 1) * step >= reach_distance:
				break

		# Geriye doğru fren zarfı (tur simülasyonu yöntemi), sürtünme çemberiyle:
		#   v_izin(j) = min( v_limit(j),  sqrt( v_izin(j+1)² + 2 · a_fren(j) · adım ) )
		#   a_fren(j) = a_fren · yüzey · max( sqrt(1 - kullanım²), taban ),  kullanım = v² · κ / a_max(v)
		# Böylece otomatik fren, viraj içinde (lastik yanal yükteyken) frenin zayıflayacağını bilerek
		# daha erken başlar; keskinleşen virajlara (Monaco tipi) yetişir.
		var allowed: float = p_vlim[p_last]
		for j: int in range(p_last - 1, 0, -1):
			var a_max: float = max_lateral_accel(allowed, p_grips[j], corner_scale, mech_grip, aero)
			var usage: float = clampf(allowed * allowed * p_kappas[j] / maxf(a_max, 0.1), 0.0, 1.0)
			var a_brake: float = brake_env * p_grips[j] * maxf(sqrt(1.0 - usage * usage), combined_brake_floor)
			allowed = minf(p_vlim[j], sqrt(allowed * allowed + 2.0 * a_brake * step))
		var p_target: float = minf(allowed, top)
		# Daha yüksek hedef hızı veren tahmin seçilir (eşitlikte ilk geçiş = çizgiye geçiş korunur).
		if p_target > target:
			target = p_target
			follow_line = pass_follow
			lats = p_lats
			v_limits = p_vlim
			last = p_last
			kappa_now = p_kappa_now
			corner_limit = p_corner

	car.corner_limit_speed = corner_limit
	# Anlık yay eğriliği: üstel yumuşatma (sabit tick → deterministik).
	var alpha: float = 1.0 - exp(-dt / maxf(curvature_smoothing_time, 0.001))
	car.path_curvature = lerpf(car.path_curvature, kappa_now, alpha)
	# F4 görseli: oyuncunun seçilen tahmini yolu (normalize lat) + hangi noktalar viraj limitli (sarı).
	if car.is_player:
		var points: int = mini(last + 1, lats.size())
		car.predicted_lats.resize(points)
		car.predicted_limited.resize(points)
		for i: int in range(points):
			car.predicted_lats[i] = lats[i] / usable
			car.predicted_limited[i] = 1 if i > 0 and i <= last and v_limits[mini(i, last)] < top * 0.97 else 0
		car.predicted_d0 = d0
		car.predicted_step = step
		car.predicted_follow_line = follow_line
	return maxf(target, min_target_speed)


## Virajda kullanılabilir fren ivmesi (sürtünme çemberi + yüzey tutuşu).
##   kullanım = v² · |κ| / a_max     fren = a_fren · yüzey · max(sqrt(1 - kullanım²), taban)
func available_brake_decel(car: F1Car, decel: float, corner_scale: float, mech_grip: float, aero: float) -> float:
	var grip: float = get_surface_grip(car.surface)
	var a_max: float = max_lateral_accel(car.current_speed, grip, corner_scale, mech_grip, aero)
	var usage: float = clampf(car.current_speed * car.current_speed * absf(grip_curvature(car)) / maxf(a_max, 0.1), 0.0, 1.0)
	return decel * grip * maxf(sqrt(1.0 - usage * usage), combined_brake_floor)


## Otomatik pilot: hedef hızın altındaysa gaz, üstündeyse fren. Kısmi değerler hedefi aşmamak için.
##   accel_now: bu tick'te tam gazla elde edilecek ivme (m/sn²), brake_now: kullanılabilir fren (m/sn²).
##   scrub_cap: yatay sürtünme tavanı (<= target). Hız tavan ile hedef arasındaysa gaz kesilir ama
##   FREN YAPILMAZ: yatay hareket yüzünden otomatik fren devreye girmez, hız yalnızca sürtünmeyle düşer.
func fill_auto_controls(controls: CarControls, speed: float, target: float, top: float, accel_now: float, brake_now: float, dt: float, scrub_cap: float = INF) -> void:
	controls.throttle = 0.0
	controls.brake = 0.0
	var throttle_target: float = minf(target, scrub_cap)
	if speed > target + 0.05:
		# Azami hızın biraz üstü (koridor/DRS bitti): fren değil süzülme (step_longitudinal hava direnci).
		if target < top - 0.5:
			controls.brake = clampf((speed - target) / maxf(brake_now * dt, 0.0001), 0.0, 1.0)
	elif speed < throttle_target:
		controls.throttle = clampf((throttle_target - speed) / maxf(accel_now * dt, 0.0001), 0.0, 1.0)


# ==============================================================================
# YATAY SÜRTÜNME (SCRUB)
# ==============================================================================
## Gerçek yatay hız (m/sn): bir önceki tick'ten bu yana ölçülen konum farkı, understeer kayması çıkarılır.
##   v = (lat - önceki_lat) · yarı_genişlik / dt - önceki_kayma_hızı
## Normalize konum farkı kullanılır: pist genişliği değişince sahte yatay hız oluşmaz.
## Bariyere dayanmış araç yerinden oynamadığı için ölçülen hız 0'dır (direksiyon basılı olsa bile).
static func measure_lateral_speed(lat_now: float, lat_prev: float, usable: float, slide_prev: float, dt: float) -> float:
	if dt <= 0.0:
		return 0.0
	return (lat_now - lat_prev) * usable / dt - slide_prev


## Bu mesafedeki sürtünme katsayısı k: pist merkez yarıçapına göre k_düzlük → k_viraj (eğrilikte doğrusal).
func scrub_coefficient(spline: TrackSpline, dist: float) -> float:
	var kappa: float = absf(spline.get_signed_kappa_at(dist))
	var kappa_straight: float = 1.0 / maxf(scrub_straight_radius, 1.0)
	var kappa_corner: float = 1.0 / maxf(scrub_corner_radius, 1.0)
	var blend: float = clampf((kappa - kappa_straight) / maxf(kappa_corner - kappa_straight, 0.000001), 0.0, 1.0)
	return lerpf(scrub_k_straight, scrub_k_corner, blend)


## Sürtünme ivmesi (m/sn², pozitif = yavaşlatır): k · v_yatay².
func scrub_decel(k: float, lateral_speed: float) -> float:
	# Yön modelinde yanal hareket kayma değil dönüştür (bedelini yol eğriliği / tutuş öder) → sürtünme yok.
	if heading_model:
		return 0.0
	return k * lateral_speed * lateral_speed


## Geçici hız tavanı: hedef · (1 - c · max(|v_yatay| - ölü_bölge, 0)), en az hedef · taban.
func scrub_speed_cap(target: float, lateral_speed: float) -> float:
	if heading_model:
		return target
	var excess: float = maxf(absf(lateral_speed) - scrub_cap_deadzone, 0.0)
	return target * clampf(1.0 - scrub_cap_c * excess, scrub_cap_floor, 1.0)


## "Yavaşla" tuşunun çalıştığı yer: şu an ve straight_check_distance ilerisi düz.
func is_straight(spline: TrackSpline, dist: float) -> bool:
	return spline.get_curvature_at(dist) < straight_curvature_max \
		and spline.get_curvature_at(dist + straight_check_distance) < straight_curvature_max


# ==============================================================================
# ADIM FONKSİYONLARI (her sabit tick)
# ==============================================================================
## Hıza göre azami yatay hız: 0'dan tepe değere çıkar, çok yüksek hızda biraz azalır.
func max_lateral_speed(speed: float) -> float:
	if speed < 1.0:
		return 0.0
	if speed <= lateral_peak_speed:
		return lerpf(lateral_speed_low, lateral_speed_peak, speed / lateral_peak_speed)
	var ratio: float = clampf((speed - lateral_peak_speed) / maxf(lateral_top_ref_speed - lateral_peak_speed, 1.0), 0.0, 1.0)
	return lerpf(lateral_speed_peak, lateral_speed_at_top, ratio)


## Yatay adım: direksiyon (ivmeli), understeer kayması, pist sınırı.
## car.understeer_excess bu tick'te taşınamayan yanal ivmeyi (m/sn²) tutar.
func step_lateral(car: F1Car, dt: float, corner_scale: float, mech_grip: float, aero: float) -> void:
	var speed: float = car.current_speed
	var agility: float = car.get_agility_mult()
	var control: float = grass_lateral_control if car.surface == Surface.GRASS else 1.0
	var steer: float = car.controls.steer
	var prev_lat_v: float = car.lateral_velocity

	# 1) Direksiyon.
	if heading_model:
		# Yön modeli: A/D aracı DÖNDÜRÜR. Direksiyon = yanal ivme (yol eğriliği × v²); yanal hız = v · sin(yön açısı)
		# birikir, üst sınır yön açısı max_heading. Düşük hızda direksiyon kilidi (en küçük dönüş yarıçapı).
		# Tuş bırakılınca direksiyon yardımı aracı pist yönüne hizalar (yanal hız söner).
		var lat_cap: float = maxf(speed, 1.0) * sin(max_heading)
		if absf(steer) > 0.02:
			car.lateral_velocity = clampf(car.lateral_velocity + steer * steer_accel(speed, agility, control) * dt, -lat_cap, lat_cap)
		elif not car.controls.hold_lateral:
			car.lateral_velocity = move_toward(car.lateral_velocity, 0.0, heading_release_decel * agility * control * dt)
		car.lateral_velocity = clampf(car.lateral_velocity, -lat_cap, lat_cap)
	else:
		# Eski kayma modeli: hedef yatay hıza sınırlı ivmeyle yaklaş (tuş bırakılınca söner, merkeze çekmez).
		var max_lat: float = max_lateral_speed(speed) * agility * control
		if absf(steer) > 0.02:
			car.lateral_velocity = move_toward(car.lateral_velocity, steer * max_lat, lateral_accel * agility * control * dt)
		else:
			car.lateral_velocity = move_toward(car.lateral_velocity, 0.0, lateral_release_decel * agility * control * dt)
		var cap: float = lateral_speed_peak * 1.2 * agility
		car.lateral_velocity = clampf(car.lateral_velocity, -cap, cap)

	# 1b) GERÇEK yol eğriliği (aracın bu tick'teki hareketinden; tahminden bağımsız):
	#     κ = κc / (1 + κc·n) − n'',  n'' = Δ(yanal hız)/dt / v²   (n metre, + sağ; κ + sola)
	#     Lastik sınırı (understeer, viraj freni, savrulma) bunu yargılar; otomatik pilot hızı tahmine göre seçer.
	var kc: float = car.spline.get_signed_kappa_at(car.distance_on_track)
	var n_m: float = car.lateral_pos * car.get_usable_half_width()
	var n_dd: float = (car.lateral_velocity - prev_lat_v) / maxf(dt, 0.0001) / maxf(speed * speed, 25.0)
	var k_raw: float = kc / maxf(1.0 + kc * n_m, 0.25) - n_dd
	car.actual_curvature = lerpf(car.actual_curvature, k_raw, 1.0 - exp(-dt / maxf(actual_curvature_smoothing, 0.001)))

	# 2) Understeer: istenen yay için gereken yanal ivme lastiğin sınırını aşıyorsa
	#    fazla = v² · |κ| - mu_etkin · g. Aracın gerçek yolu daha geniş bir yaydır; fark,
	#    yayın dışına doğru (sola dönüşte sağa) bu kadar yanal ivme olarak ortaya çıkar.
	#    Kayan lastik tutunan lastikten az tutar (kayma sürtünmesi < tutunma sürtünmesi): kayma sürdükçe
	#    tutuş slide_grip_factor'a iner, araç mevcut yayını da tutamaz ve fren hızı düşürene kadar dışa taşar.
	var grip: float = get_surface_grip(car.surface)
	if absf(car.slide_velocity) > slide_threshold:
		grip *= slide_grip_factor
	var a_max: float = max_lateral_accel(speed, grip, corner_scale, mech_grip, aero)
	var k_grip: float = grip_curvature(car)
	var excess: float = speed * speed * absf(k_grip) - a_max
	if excess > 0.0 and speed > min_corner_speed * sqrt(grip):
		car.understeer_excess = excess
		var outward: float = 1.0 if k_grip > 0.0 else -1.0
		car.slide_velocity += outward * excess * understeer_gain * dt
	else:
		car.understeer_excess = 0.0
		# Boş kalan tutuşla kayma toparlanır (fren yapınca boş tutuş artar → kayma durur).
		var recovery: float = (maxf(-excess, 0.0) * slide_recovery_gain + slide_recovery_min) * grip
		car.slide_velocity = move_toward(car.slide_velocity, 0.0, recovery * dt)
	car.slide_velocity = clampf(car.slide_velocity, -max_slide_speed, max_slide_speed)

	# 3) Konum + pist sınırı (bariyer / pit duvarı): dışarı geçilemez.
	var usable: float = car.get_usable_half_width()
	car.lateral_pos += (car.lateral_velocity + car.slide_velocity) / usable * dt
	var side: float = 1.0 if car.lateral_pos >= 0.0 else -1.0
	var limit: float = car.spline.get_track_limit_lateral(car.distance_on_track, side)
	car.is_at_track_limit = false
	if car.lateral_pos > limit:
		car.lateral_pos = limit
		car.lateral_velocity = minf(car.lateral_velocity, 0.0)
		car.slide_velocity = minf(car.slide_velocity, 0.0)
		car.is_at_track_limit = true
	elif car.lateral_pos < -limit:
		car.lateral_pos = -limit
		car.lateral_velocity = maxf(car.lateral_velocity, 0.0)
		car.slide_velocity = maxf(car.slide_velocity, 0.0)
		car.is_at_track_limit = true


## Boyuna adım: kontrol girdisi (gaz/fren) + kayıplar.
##   accel_now: tam gaz ivmesi (çekiş dahil), brake_now: kullanılabilir fren, kerb_loss_mult: kerb kayıp çarpanı.
func step_longitudinal(car: F1Car, dt: float, top: float, accel_now: float, brake_now: float, kerb_loss_mult: float) -> void:
	var speed: float = car.current_speed
	var controls: CarControls = car.controls
	speed += controls.throttle * accel_now * dt
	speed -= controls.brake * brake_now * dt
	# Azami hızın üstünde hava direnci (süzülme).
	if speed > top:
		speed = maxf(top, speed - coast_decel * dt)

	# Yatay sürtünme (scrub): k · v_yatay², bu tick'in başında F1Car._update_on_track'te hesaplandı.
	# Gaz/fren teriminden bağımsız ayrı bir sürtünme; gaz açıkken bile net ivmeyi düşürür.
	speed -= car.scrub_decel * dt
	# Kayma sürtünmesi: understeer fazlasıyla orantılı, küçük.
	speed -= understeer_scrub * car.understeer_excess * dt
	match car.surface:
		Surface.KERB:
			speed -= kerb_drag * kerb_loss_mult * dt
		Surface.GRASS:
			# Çim: hız grass_speed'e üstel olarak düşer (v - hedef) · oran.
			if speed > grass_speed:
				speed -= (speed - grass_speed) * grass_drag_rate * dt
	if car.is_at_track_limit:
		speed -= barrier_scrape_decel * dt
	car.current_speed = maxf(speed, 0.0)


## Yüzeye göre motor çekişi (çimde patinaj).
func get_traction(surface: int) -> float:
	return grass_traction if surface == Surface.GRASS else 1.0


## Yön modeli: tam direksiyonda yanal ivme (m/sn²) — çeviklik ve çim kontrolüyle; düşük hızda kilit (v² / R_min).
func steer_accel(speed: float, agility: float, control: float) -> float:
	return minf(lateral_accel * agility * control, maxf(speed * speed, 1.0) / maxf(min_turn_radius, 1.0))


## Lastiğin yargıladığı yol eğriliği: yön modelinde aracın GERÇEK hareketi, eski modelde otomatik pilot tahmini.
func grip_curvature(car: F1Car) -> float:
	return car.actual_curvature if heading_model else car.path_curvature

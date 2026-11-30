class_name CarControls
extends RefCounted
## F1 AutoRace PC — Tek kontrol girdisi katmanı (turn-physics).
##
## Fizik (CarPhysics) aracı YALNIZCA bu nesne üzerinden sürer:
##   throttle 0..1 (gaz), brake 0..1 (fren), steer -1..+1 (sol/sağ).
## Kim doldurursa doldursun fizik kodu değişmez:
##   • Otomatik pilot (CarPhysics.fill_auto_controls): her tick gaz/freni hedef hıza göre doldurur.
##   • Oyuncu: steer (A/D, ←/→) + manual_slow ("Yavaşla", S / ↓ — yalnızca düzlükte etkili).
##     + attack ("Atak", W / ↑ — geç fren, erken gaz; kalkışta tepki tuşu).
##   • AI: steer (F1AIDriver) — gaz/fren oyuncuyla aynı otomatik pilottan gelir.
##   • İleride online: ağdan gelen girdiler aynı alanlara yazılır. Kart seçimleri ayrı bir olaydır:
##     RaceManager.submit_card_decision (bkz. CLAUDE.md "KART SEÇİMİ SÜRERKEN").

var throttle: float = 0.0
var brake: float = 0.0
var steer: float = 0.0
## Oyuncu "Yavaşla" tuşunu basılı tutuyor (düzlükte birinin arkasına geçmek için).
var manual_slow: bool = false
## Yön modeli: true ise direksiyon nötrken yanal hız söndürülmez (AI / oto çizgi istediği yanal hızı korur).
## Oyuncu A/D bırakınca false → direksiyon yardımı aracı pist yönüne hizalar.
var hold_lateral: bool = false
## Oyuncu "Atak" tuşunu (W / ↑) basılı tutuyor: geç fren + erken gaz (limit payı %100), risk yüksek.
var attack: bool = false


func reset() -> void:
	throttle = 0.0
	brake = 0.0
	steer = 0.0
	manual_slow = false
	hold_lateral = false
	attack = false

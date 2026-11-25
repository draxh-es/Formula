extends Node
## F1 AutoRace PC — Sistemler arası gevşek bağlı iletişim için merkezi sinyal veri yolu.
## Sinyaller yalnızca burada tanımlanır; yayıncı ve dinleyiciler birbirini tanımaz.

## Oyuncu verisinde herhangi bir değişiklik oldu (genel yenileme tetikleyicisi).
signal state_changed()
## Para veya elmas miktarı değişti.
signal currencies_changed(coins: int, diamonds: int)
## VIP seviyesi değişti (0..3).
signal vip_changed(vip_level: int)
## Arayüzde bir ekrana geçiş istendi (örn. "home", "garage").
signal navigation_requested(screen_id: String)
## Sağ alt köşede gösterilecek bildirim (toast).
signal notification_pushed(message: String, color: Color)
## Yarış başlatma isteği — Aşama 5 ve sonrasında yarış sahnesi tarafından dinlenecek.
signal race_requested(mode_config: Dictionary)

# ------------------------------------------------------------------------------
# GARAJ (Aşama 6)
# ------------------------------------------------------------------------------
## Takılı parçalar veya envanter değişti (takma, birleştirme, satış, yeni parça).
signal garage_updated()
## İki parça birleştirildi; new_part yükseltilmiş ana parçadır (aynı uid).
signal part_merged(new_part: Dictionary)
## Envanterden bir parça araca takıldı.
signal part_equipped(part: Dictionary)

# ------------------------------------------------------------------------------
# PİLOTLAR (Aşama 7)
# ------------------------------------------------------------------------------
## Pilot koleksiyonu, ustalık seviyeleri veya pilot ayarları değişti (ör. takım renkleri).
signal drivers_updated()
## Aktif pilot değişti (araç statları ve yarış kimliği güncellenir).
signal driver_selected(driver_id: String)
## Pilot açıldı (is_duplicate = false) veya zaten açıkken tekrar çıktı (is_duplicate = true: ustalık +1 / tazminat).
signal driver_unlocked(driver_id: String, is_duplicate: bool)

# ------------------------------------------------------------------------------
# MAĞAZA & SANDIKLAR (Aşama 8)
# ------------------------------------------------------------------------------
## Sahip olunan ücretsiz kutu/sandık sayıları değişti.
signal crates_updated()
## Kutu/sandık açıldı; results: GameState'in işlediği ödül sözlükleri.
signal crate_opened(crate_id: String, results: Array)
## Yarış sonu ödülleri hesaba aktarıldı.
signal race_rewards_claimed(rewards: Dictionary)

# ------------------------------------------------------------------------------
# VIP & GELİŞTİRİCİ (Aşama 9)
# ------------------------------------------------------------------------------
## Geliştirici modu açıldı / kapandı.
signal dev_mode_changed(unlocked: bool)
## Geliştirici panelini aç/kapat isteği (F12 veya [DEV F12] butonu).
signal dev_console_toggle_requested()
## Aktif yarışa test komutu (Aşama 12–13 GP lastik / pit / bayrak testleri).
signal dev_race_command_issued(command: String, payload: Dictionary)

# ------------------------------------------------------------------------------
# GÖREVLER (Aşama 10)
# ------------------------------------------------------------------------------
## Görev listesi veya ilerlemesi değişti.
signal missions_updated()
## Bir görev tamamlandı (ödülü henüz alınmadı).
signal mission_completed(mission: Dictionary)
## Görev / bonus ödülü alındı.
signal mission_claimed(mission: Dictionary, rewards: Dictionary)

# ------------------------------------------------------------------------------
# KARİYER & LİGLER (Aşama 11)
# ------------------------------------------------------------------------------
## Kupa sayısı değişti.
signal trophies_changed(new_trophies: int, delta: int)
## Lig değişti (yükselme veya düşme).
signal league_changed(old_league_index: int, new_league_index: int)
## Kariyer aşaması geçildi.
signal career_stage_completed(stage_number: int, is_first_clear: bool)


## Kısa yol: bildirim gönderir.
func push_notification(message: String, color: Color = Color(0.93, 0.94, 0.96)) -> void:
	notification_pushed.emit(message, color)

# Aşama 13 — Yarış kontrol / GP sezonu
## Bayrak değişti (GameConstants.FlagState) ve yayın mesajı.
signal flag_state_changed(flag_state: int, message: String)
## Bir araç yarış dışı kaldı (DNF).
signal car_retired(driver_name: String, reason: String)
## GP sezonu puan durumu / takvim değişti.
signal gp_season_updated()

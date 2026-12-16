# Çalışma paneli

Üst dashboard'daki **Çalışma** sekmesi, günlük 00–24 çizelgesini ve oturuma bağlı notları gösterir.
Doğrudan açmak için: `qs -c caelestia ipc call drawers openWork`.

- **Serbest:** duraklatılabilir çalışma sayacı.
- **Hedef:** seçilen süre dolunca tamamlanan oturum.
- **Pomodoro:** odak bitince molaya, mola bitince odağa geçer. Her aşama **Devam et** ile başlar; kullanılmayan mola süresi kayda eklenmez.
- Bir oturumun çalışma aralıkları çizelgede ayrı bloklardır. Aradaki boşluklar duraklamalardır. Net süre molaları içermez.
- Notlar yazı değiştikten 500 ms sonra, odak kaybolduğunda veya panel kapandığında kaydedilir. **Kaydedildi** yalnızca veritabanı işlemi başarılı olduğunda gösterilir. Kaydedilen nota tıklamak düzenlemeyi açar; **Yeni not** ayrı zaman damgalı not oluşturur. Boş metin mevcut notu silmez.
- Gün değiştirmek geçmişi açar. Gece yarısını aşan oturum her güne düşen süreyle görünür. Bugün seçiliyken tarih gece yarısında ilerler.
- Uyku, yeniden başlatma veya 20 saniyeden uzun heartbeat kesintisi oturumu son doğrulanmış noktada duraklatır. En fazla 3 saniyelik son aralık sayılmayabilir. Kısa shell yeniden başlatmalarında oturum sürer. Saat değişimi süreyi şişirmez.
- Sessizlik ve ekranı açık tutma yalnızca çalışan odak aşamasında etkilidir. DND, oyun modu ve elle açılan ekran koruması değiştirilmez. Kritik sistem bildirimleri ve shell hata/uyarı mesajları korunur.
- Zaman araçları çalışma oturumundan bağımsızdır. Kronometre duraklatılabilir; geri sayım ve saatli hatırlatıcı gerçek saate göre dolar. Shell kapalıyken bildirim gösterilmez; tekrar açıldığında geciken hatırlatma bir kez işlenir. Hatırlatma günü panelde seçilen gündür.

Veriler: `$XDG_STATE_HOME/caelestia/work.sqlite3` (varsayılan `~/.local/state/caelestia/work.sqlite3`). SQLite işlemleriyle kaydedilir; dosya izni `0600`. Yedek için SQLite backup API'si kullanılabilir. Yeni paket veya ağ servisi gerekmez.

Doğrulama:

```sh
python3 utils/check_work_sessions.py
python3 utils/check_work_ui.py  # Açık bir Wayland oturumunda; geçici veritabanı kullanır.
python3 utils/check_work_dashboard.py  # Kurulu shell'de paneli ve fareyle yeniden açılmayı kontrol eder.
```

Canlı durum: `qs -c caelestia ipc call work status`.
Odak politikaları: `qs -c caelestia ipc call work policies`.

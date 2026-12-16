# DevSpace

**ChatGPT, Claude veya başka bir yapay zeka uygulamasının kendi Windows bilgisayarınızdaki projelerde çalışmasına izin verin.**

DevSpace, Windows için küçük bir yerel MCP sunucusudur. Yapay zeka uygulamanız ona herkese açık bir tünel üzerinden bağlanır ve ardından yerel klasörlerinizdeki kodu okuyabilir, arayabilir, düzenleyebilir ve çalıştırabilir. Dosyalar bilgisayarınızda kalır ve ek bir hizmete hiçbir şey yüklenmez: DevSpace yalnızca tüneli açar ve yapay zeka uygulamasının isteklerini yanıtlar.

![Çalışan DevSpace penceresi](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [diğer diller](../README.md)

## İçindekiler

- [Hızlı başlangıç](#hızlı-başlangıç)
- [Pencere](#pencere)
- [Ayarlar](#ayarlar)
- [Tüneller ve sıraları](#tüneller-ve-sıraları)
- [ChatGPT, Claude ve Gemini'ye bağlanma](#chatgpt-claude-ve-geminiye-bağlanma)
- [Yapay zeka neler yapabilir](#yapay-zeka-neler-yapabilir)
- [Güvenlik](#güvenlik)
- [Güncellemeler](#güncellemeler)
- [Sorun giderme](#sorun-giderme)
- [Kaynak koddan derleme](#kaynak-koddan-derleme)

## Hızlı başlangıç

1. `devspace-gui.exe` dosyasını [Releases](https://github.com/snakex21/devspace-go/releases) sayfasından indirin ve kendi klasörüne koyun, örneğin `C:\DevSpace`. `devspace.exe`, pencere olmadan çalışan aynı sunucudur; konsol için kullanılır.
2. Kalıcı bir genel adres için ücretsiz bir [ngrok](https://ngrok.com) hesabı açın. `ngrok.exe` dosyasını DevSpace'in yanındaki `tools` klasörüne koyun, `ngrok config add-authtoken <belirteciniz>` komutunu bir kez çalıştırın ve ngrok panelinden ücretsiz sabit alan adınızı (örneğin `name.ngrok-free.app`) kopyalayın.
3. `devspace-gui.exe` dosyasına çift tıklayın. İlk başlatmada yanına açıklamalı bir `devspace.toml` yazar ve sunucuyu ile tüneli başlatır.
4. **Ayarlar** bölümünde proje klasörlerinizi ekleyin ve ngrok alan adını yapıştırın, ardından **Kaydet** ve **Yeniden başlat** düğmelerine tıklayın.
5. "MCP sunucu adresi" yanındaki **Kopyala** düğmesine tıklayın ve bu adresi yapay zeka uygulamanıza ekleyin (bkz. [Bağlanma](#chatgpt-claude-ve-geminiye-bağlanma)).

Kurulum programına ya da komut satırına gerek yoktur. Tüm ayarlar pencerede ve `devspace.toml` dosyasındadır; ikisi de senkron kalır.

## Pencere

**Genel bakış** şunları gösterir:

- **MCP sunucu adresi**: gizli yolu içeren genel adres. **Göster** düğmesine tıklayana kadar gizlidir; **Kopyala** onu kopyalar;
- kullanılan **Tünel** ve durumu;
- **Yerel adres** (`http://127.0.0.1:7676/mcp`) ve ayar dosyası;
- **Başlat**, **Durdur** ve **Yeniden başlat**, ayrıca **Nasıl bağlanırım?**;
- **Günlük**: yapay zekanın yaptığı her araç çağrısı için bir satır (ne, nerede, sonuç ve zaman), ayrıca bağlantı mesajları ve hatalar. Tümü / Araçlar / Bağlantı / Hatalar ile filtreleyebilir veya içinde arama yapabilirsiniz.

![Nasıl bağlanılır](../docs/img/en-help.png)

Aynı bağlantı noktasında başka bir DevSpace zaten çalışıyorsa (örneğin konsol sürümü), pencere bunu belirtir ve **Devral** ya da **Yalnızca görüntüle** seçeneklerini sunar.

DevSpace, Windows ile birlikte başlayabilir (Başlangıç klasörünüzde bir kısayol) ve bildirim alanında kalabilir. Tepsi simgesi durumu gösterir; menüsünde Göster, Adresi kopyala, Yeniden başlat ve Çıkış bulunur.

## Ayarlar

![Ayarlar](../docs/img/en-settings-dark.png)

| Bölüm | Neyi ayarlarsınız |
|---|---|
| Yerel adres | Dinleme adresi (`127.0.0.1` = yalnızca bu bilgisayar, önerilir) ve bağlantı noktası (varsayılan `7676`). |
| Klasörler | Yapay zekanın açabileceği proje klasörleri; ilki varsayılandır. **Proje dışına erişim**: Tüm bilgisayar (varsayılan), Listelenen klasörler veya Yalnızca proje. |
| Görünüm ve dil | 48 dil (ya da Windows dili), Açık, Koyu veya Sistem teması, günlüğün ayrıntı düzeyi. |
| Başlat | Pencere açıldığında sunucuyu ve tüneli başlat (varsayılan açık); Windows ile başlat; simgeyi bildirim alanında tut. |
| Tünel | Tünel sırası, ngrok alan adı ve `ngrok.exe` yolu, kalıcı Cloudflare adresi ve belirteci, gizli yol. |
| Güncellemeler | Güncellemeleri denetle ve başlangıçta denetlenip denetlenmeyeceği (en fazla günde bir kez). |
| Geri yükle | **Varsayılan ayarları geri yükle**: mevcut dosya `devspace.toml.bak-<tarih-saat>` olarak saklanır; yeni bir tane istemediğiniz sürece gizli yol kalır. Her bölümün ayrıca kendi **Varsayılanları geri yükle** bağlantısı vardır. |

Değişiklikler **Kaydet** ile kaydedilir. Bazıları (bağlantı noktası, tünel) **Yeniden başlat** sonrasında uygulanır; pencere bunu size bildirir.

## Tüneller ve sıraları

Yapay zeka uygulaması bulutta çalışır, bu yüzden bilgisayarınıza giden herkese açık bir HTTPS adresine ihtiyaç duyar. DevSpace tünelleri listenin en üstünden başlayarak dener ve çalışan ilkini kullanır:

![Tünel sırası](../docs/img/en-tunnels-dark.png)

| Tünel | Adres | Gerekenler |
|---|---|---|
| Kalıcı Cloudflare adresi | Kendi ana bilgisayar adınız, asla değişmez | Cloudflare'de bir alan adı ve Cloudflare Zero Trust'tan bir tünel belirteci; `tools` içinde `cloudflared.exe`. |
| **ngrok (önerilen)** | Ücretsiz sabit alan adınız, asla değişmez | Ücretsiz bir ngrok hesabı, `tools` içinde `ngrok.exe`, `ngrok config add-authtoken` ile kaydedilmiş yetkilendirme belirteci ve **Ayarlar** içinde alan adı. |
| Hızlı Cloudflare tüneli | Rastgele, her başlatmada yeni | `tools` içinde `cloudflared.exe`. Hesap gerekmez. |
| pinggy | Rastgele, her başlatmada yeni | `ssh.exe` (Windows ile birlikte gelir). Hesap gerekmez; ücretsiz oturumların süresi sınırlıdır. |

Sabit bir adres önemlidir: rastgele bir adres kullanırsanız her yeniden başlatmadan sonra yeni adresi yapay zeka uygulamanıza yapıştırmanız gerekir. Bu yüzden ücretsiz sabit alan adlı ngrok önerilen seçenektir. Bir tüneli atlamak için işaretini kaldırın, sırayı değiştirmek için okları kullanın ya da DevSpace'i yalnızca yerel tutmak için `devspace.toml` içinde `provider = 'off'` ayarlayın.

Tünel koptuğunda (uyku, ağ değişikliği, sağlayıcının sınırı), DevSpace bunu fark eder ve yeniden bağlanır; gerekirse bir sonraki tünele geçer.

## ChatGPT, Claude ve Gemini'ye bağlanma

Pencereden **MCP sunucu adresi** adresini kopyalayın. `https://name.ngrok-free.app/mcp/<secret>` gibi görünür. Bunu yapay zeka uygulamanıza uzak bir MCP sunucusu olarak ekleyin. DevSpace Streamable HTTP taşıma yöntemini kullanır ve oturum açma (OAuth) gerektirmez.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer mode'u açın, ardından Create → adresi yapıştırın → Authentication: none.
- **Claude** (claude.ai veya masaüstü uygulaması): Settings → Connectors → Add custom connector → adresi yapıştırın.
- **Gemini**: Gemini CLI, MCP sunucularına bağlanır (`settings.json` dosyasında `"httpUrl"`). Bu metin yazıldığında Gemini web uygulamasında özel bağlayıcılar yoktu.

DevSpace, ChatGPT ile test edilmiştir. Claude ve Gemini aynı MCP standardını izler ancak DevSpace ile henüz test edilmemiştir.

Yapay zeka uygulamalarındaki menü adları sürüme ve dile göre farklılık gösterebilir.

## Yapay zeka neler yapabilir

Yapay zeka, proje klasörlerinizden birini çalışma alanı olarak açar ve ardından şu araçları kullanır:

| Araç | Ne yapar |
|---|---|
| `open_workspace`, `open_default_workspace` | Bir proje klasörünü açar (ve içindeki `AGENTS.md` / `CLAUDE.md` dosyasını okur). |
| `read`, `write`, `edit` | Dosyaları okur, yazar, bölümlerini değiştirir. |
| `mkdir`, `move`, `ls` | Klasör oluşturur, taşır veya yeniden adlandırır, listeler. |
| `grep`, `glob` | İçerikte ve dosya adlarında arama yapar. |
| `bash`, `bash_jobs` | Komutları çalıştırır (varsayılan PowerShell; seçerseniz cmd, pwsh veya bash); uzun sürenleri arka planda da çalıştırır ve bunları pencereden durdurabilirsiniz. |

## Güvenlik

- **Gizli yol.** Genel adres `/mcp/<secret>` ile biter. Bu olmadan tünel üzerinden gelen istekler `404` alır. Böylece tünel adresini bulan yabancılar içeri giremez. Adresin tamamını bir parola gibi değerlendirin. Sızarsa **Ayarlar** içinde **Yeni oluştur** düğmesine tıklayın ve yeni adresi yapay zeka uygulamanıza yapıştırın.
- **Tüm diske erişim varsayılandır.** "Tüm bilgisayar" ile yapay zeka, sürücülerinizdeki herhangi bir klasörü okuyabilir ve yazabilir; yalnızca açık projeyi değil. Kimlik bilgisi depoları (SSH anahtarları, tarayıcı parolaları ve benzerleri) ile DevSpace'in kendi ayarları her zaman engellenir. Erişimi sınırlamak için **Listelenen klasörler** ya da **Yalnızca proje** seçin. Projenin dışındaki her erişim `.devspace-state\outside-access.log` dosyasına kaydedilir.
- **Komutlar sizin adınıza çalışır.** `bash` aracı komutları Windows hesabınızın yetkileriyle çalıştırır. Yalnızca güvendiğiniz yapay zeka uygulamalarını bağlayın ve günlüğü izleyin.
- **Yalnızca yerel.** `provider = 'off'` ile dışarıdan hiçbir şeye ulaşılamaz; sunucu `127.0.0.1` üzerinde dinler.

## Güncellemeler

**Ayarlar → Güncellemeler → Güncellemeleri denetle** bu deponun [GitHub sürümlerine](https://github.com/snakex21/devspace-go/releases) bakar. "DevSpace başladığında denetle (günde en fazla bir kez)" açıkken (varsayılan), en fazla günde bir kez bakar ve yalnızca bilgi verir; siz tıklamadan hiçbir şey kurulmaz.

**İndir ve kur**, `devspace-gui.exe`, `devspace.exe` ve `SHA256SUMS` dosyalarını indirir ve her iki dosyayı da sağlama toplamlarıyla kontrol eder. Bir toplam uyuşmazsa hiçbir şey değişmez. Aksi halde DevSpace kapanır, dosyalarını değiştirir, önceki dosyaları `.old` olarak saklar ve yeniden başlar. **Yenilikler** sürüm notlarını gösterir. **Önceki sürüme dön** `.old` dosyalarını geri getirir.

`devspace.toml` dosyanıza ve `.devspace-state` klasörünüze güncelleme dokunmaz.

## Sorun giderme

| Sorun | Yapılacak |
|---|---|
| "Port 7676 is in use" | Bağlantı noktasını başka bir program kullanıyor. Pencere programın adını gösterir; **Ayarlar** içinde başka bir bağlantı noktası seçin ya da diğer programı kapatın. Başka bir DevSpace ise Devral seçeneğini kullanın. |
| Tünel başlamıyor | Günlüğü kontrol edin (Bağlantı filtresi). ngrok için: `tools` içinde `ngrok.exe` var mı, yetkilendirme belirteci kaydedildi mi, alan adı doğru mu? DevSpace bunun ardından bir sonraki tüneli dener. |
| Yapay zeka uygulaması bağlanamıyor | Adresi yeniden kopyalayın (gizli yolunuzla bitmelidir), durumun "Çalışıyor" olduğunu ve tünelin "ngrok — çalışıyor" gösterdiğini kontrol edin. Rastgele bir tünelde adres her başlatmada değişir. |
| Yeniden başlattıktan sonra adres değişti | Sabit bir tünel kullanın: sabit alan adlı ngrok veya kalıcı bir Cloudflare adresi. |
| Ayarlar bozuldu | **Ayarlar** → **Geri yükle** → **Varsayılan ayarları geri yükle**. Eski dosya `devspace.toml.bak-...` olarak kalır. |
| DevSpace çöktü | Kendiliğinden yeniden başlar ve bir sonraki sefer kısa bir rapor gösterir. Tam günlük `.devspace-state\logs` içindedir. |

## Kaynak koddan derleme

DevSpace 3, [Zig](https://ziglang.org) 0.15.2 ile yazılmıştır ve başka bağımlılığı yoktur.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe ve devspace.exe
zig.cmd build test                     # birim testleri
zig.cmd build -Doptimize=ReleaseSafe   # sürüm derlemesi
```

`zig.cmd`, `tools\` içindeki sabitlenmiş derleyiciyi çalıştırır (bkz. [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI ve dayanıklılık testleri `tests\` içindedir; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ve [docs/RESILIENCE.md](../docs/RESILIENCE.md) tasarımı ve test sonuçlarını açıklar.

3.0 öncesi sürümler Go ile yazılmıştı. Bu kod git geçmişinde (geçişten önceki etiket veya commit) bulunur; DevSpace 3 eski `.devspace\config.json` dosyasını bir kez okur ve ondan `devspace.toml` yazar.

Birlikte gelen bileşenlerin lisansları için [NOTICE.md](../NOTICE.md) dosyasına bakın.

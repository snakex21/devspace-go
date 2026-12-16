# DevSpace

**ChatGPT, Claude veya başka bir yapay zeka uygulamasının bilgisayarınızdaki projelerde çalışmasına izin verin.**

DevSpace, Windows için (pencereyle) ve Linux ile macOS için (konsol programı, deneysel) küçük bir yerel MCP sunucusudur. Yapay zeka uygulamanız ona genel bir tünel üzerinden bağlanır ve ardından yerel klasörlerinizdeki kodu okuyabilir, arayabilir, düzenleyebilir ve çalıştırabilir. Dosyalar bilgisayarınızda kalır ve ek bir hizmete hiçbir şey yüklenmez: DevSpace yalnızca tüneli açar ve yapay zeka uygulamasının isteklerini yanıtlar.

![DevSpace penceresi, çalışıyor](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [diğer diller](../README.md)

## İçindekiler

- [Hızlı başlangıç](#hızlı-başlangıç)
- [Linux ve macOS (deneysel)](#linux-ve-macos-deneysel)
- [DevSpace 2.x'ten yükseltme](#devspace-2xten-yükseltme)
- [Pencere](#pencere)
- [Ayarlar](#ayarlar)
- [Tüneller ve sıraları](#tüneller-ve-sıraları)
- [ChatGPT, Claude ve Gemini'yi bağlama](#chatgpt-claude-ve-geminiyi-bağlama)
- [Yapay zeka neler yapabilir](#yapay-zeka-neler-yapabilir)
- [Güvenlik](#güvenlik)
- [Güncellemeler](#güncellemeler)
- [Sorun giderme](#sorun-giderme)
- [Kaynak koddan derleme](#kaynak-koddan-derleme)

## Hızlı başlangıç

1. [Releases](https://github.com/snakex21/devspace-go/releases) sayfasından `devspace-gui.exe` dosyasını indirin ve kendi klasörüne koyun, örneğin `C:\DevSpace`. `devspace.exe` ise pencere olmadan aynı sunucudur, konsol için.
2. Kalıcı bir genel adres için ücretsiz bir [ngrok](https://ngrok.com) hesabı açın. `ngrok.exe` dosyasını DevSpace'in yanındaki `tools` klasörüne koyun, `ngrok config add-authtoken <your token>` komutunu bir kez çalıştırın ve ngrok panelinden ücretsiz sabit alan adınızı (örneğin `name.ngrok-free.app`) kopyalayın.
3. `devspace-gui.exe` dosyasına çift tıklayın. İlk başlatmada yanına açıklamalı bir `devspace.toml` yazar, sunucuyu ve tüneli başlatır.
4. **Ayarlar** sekmesinde proje klasörlerinizi ekleyin ve ngrok alan adını yapıştırın, ardından **Kaydet** ve **Yeniden başlat** düğmelerine tıklayın.
5. "MCP sunucu adresi" yanındaki **Kopyala** düğmesine tıklayın ve bu adresi yapay zeka uygulamanıza ekleyin (bkz. [Bağlanma](#chatgpt-claude-ve-geminiyi-bağlama)).

Kurulum programı ve komut satırı gerekmez. Tüm ayarlar pencerede ve `devspace.toml` dosyasındadır; ikisi her zaman senkron kalır.

## Linux ve macOS (deneysel)

3.1 sürümünden beri her sürümde konsol paketleri de var: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) ve `devspace-macos-x64.tar.gz` (Intel). Bu, `devspace.exe` ile aynı araçlara ve tünellere sahip aynı sunucudur, ancak pencere olmadan çalışır: ayarlar `devspace.toml` içindedir. Bu paketler GitHub'da otomatik olarak derlenip test ediliyor, ancak gerçek makinelerde henüz az kullanıldı; bu yüzden sorunları bildirin.

1. Sisteminiz için paketi ve `SHA256SUMS` dosyasını [Releases](https://github.com/snakex21/devspace-go/releases) sayfasından indirin, kontrol edin (`sha256sum -c SHA256SUMS --ignore-missing`, macOS'ta `shasum -a 256 -c SHA256SUMS --ignore-missing`) ve açın: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` ve açma aracınız izni kaybettiyse `chmod +x devspace`. macOS'ta program notarize edilmemiştir; macOS açmayı reddederse `xattr -d com.apple.quarantine devspace` komutunu çalıştırın (yalnızca sağlama toplamını kontrol ettiğiniz bir dosya için).
3. `./devspace` çalıştırın. İlk başlatmada Linux'ta `~/.config/devspace/` içine (ayarlanmışsa `$XDG_CONFIG_HOME/devspace`), macOS'ta `~/Library/Application Support/DevSpace/` içine açıklamalı bir `devspace.toml` yazar; durumu yanındaki `.devspace-state` içinde tutar ve sunucuyu ile tüneli başlatır. Taşınabilir kurulum için programın yanına bir `devspace.toml` koyun: o zaman bu klasör kullanılır. `--config FILE` başka bir dosya seçer.
4. Tünel programları: `ngrok` veya `cloudflared` kurun (`PATH` içinde) ya da programın veya `devspace.toml` dosyasının yanındaki bir `tools` klasörüne koyun; pinggy `ssh` (OpenSSH) kullanır.
5. `devspace.toml` dosyasını düzenleyin (proje klasörleri `[workspaces]` altında, ngrok alan adı `[tunnel.ngrok]` altında), sonra Ctrl+C ile DevSpace'i durdurup yeniden başlatın. Konsoldaki kutudan MCP sunucu adresini kopyalayıp yapay zeka uygulamanıza ekleyin (bkz. [Bağlanma](#chatgpt-claude-ve-geminiyi-bağlama)).

Windows'tan farklı olanlar:

- `bash` aracı giriş kabuğunuz `bash -l` (bash yoksa `sh`) komutunu çalıştırır; `shell = 'powershell'` ile PowerShell 7 (`pwsh`).
- Tam erişim, anahtarlıkları (`~/Library/Keychains`, `~/.local/share/keyrings`), tarayıcı profillerini ve DevSpace'in kendi ayar klasörünü de engeller. `devspace.toml` ve durum dosyaları yalnızca sizin tarafınızdan okunabilir.
- Bir komut durdurulduğunda, başlattığı her şey de durdurulur; oturumunu bilerek bırakan programlar (daemon'lar, `setsid`) hariç.
- Otomatik güncelleme yok: yeni paketi indirin ve programı değiştirin.
- Sistemle birlikte başlatma dahili değildir. İsterseniz Linux'ta bir systemd kullanıcı servisi (`~/.config/systemd/user/devspace.service` içinde `ExecStart=/path/to/devspace` ve `Restart=on-failure`, sonra `systemctl --user enable --now devspace`) veya macOS'ta `KeepAlive` içeren bir LaunchAgent kullanın.

## DevSpace 2.x'ten yükseltme

**DevSpace 3.0.0 yalnızca Windows içindi.** 3.1 sürümünden itibaren Linux ve macOS için yukarıdaki konsol paketleri var (deneysel); orada DevSpace 2.x kullanmaya da devam edebilirsiniz.

1. DevSpace 2.x'i kapatın.
2. `devspace-gui.exe` dosyasını (konsol kullanıyorsanız `devspace.exe` dosyasını da) eski DevSpace klasörünüze veya yeni bir klasöre koyun ve `devspace-gui.exe` dosyasına çift tıklayın.
3. **Yeni adresi yapay zeka uygulamanıza yapıştırın.** DevSpace 2.x'te gizli yol yoktu, bu yüzden yapay zeka uygulamanızdaki adres `/mcp` ile bitiyor ve tünel üzerinden artık çalışmayacak. Pencereden yeni **MCP sunucu adresi** adresini kopyalayın (adres `/mcp/<secret>` ile biter) ve yapay zeka uygulamanızdaki eski adresi değiştirin: eski bağlayıcıyı kaldırın ve bu adresle yenisini ekleyin.

Ayarlarınız korunur: DevSpace 3, ilk başlatmada eski `.devspace\config.json` dosyasını bir kez okur (klasörler, port, erişim modu, tünel, ngrok alan adı) ve `devspace.toml` dosyasını yazar. `tools` klasörü (`ngrok.exe`, `cloudflared.exe`) daha önceki gibi kullanılır. Kalıcı bir Cloudflare adresi kullanıyorsanız, onu yeni tünel portuna yönlendirin (bkz. [Tüneller](#tüneller-ve-sıraları)).

## Pencere

**Genel bakış** şunları gösterir:

- **MCP sunucu adresi**: gizli yollu genel adres. **Göster** düğmesine tıklayana kadar gizlidir; **Kopyala** onu kopyalar.
- Kullanılan **Tünel** ve durumu.
- **Yerel adres** (`http://127.0.0.1:7676/mcp`) ve ayar dosyası.
- **Başlat**, **Durdur** ve **Yeniden başlat**, ayrıca **Nasıl bağlanırım?**.
- **Günlük**: yapay zekanın yaptığı her araç çağrısı için bir satır (ne, nerede, sonuç ve zaman), ayrıca bağlantı mesajları ve hatalar. Tümü / Araçlar / Bağlantı / Hatalar ile filtreleyebilir veya içinde arama yapabilirsiniz.

![Nasıl bağlanılır](../docs/img/en-help.png)

Aynı portta başka bir DevSpace zaten çalışıyorsa (örneğin konsol sürümü), pencere bunu belirtir ve **Devral** veya **Yalnızca görüntüle** seçeneklerini sunar.

DevSpace, Windows ile birlikte başlayabilir (Başlangıç klasöründe bir kısayol) ve bildirim alanında yaşayabilir. Bildirim alanı simgesi durumu gösterir; menüsünde Göster, Adresi kopyala, Yeniden başlat ve Çıkış bulunur.

## Ayarlar

![Ayarlar](../docs/img/en-settings-dark.png)

| Bölüm | Neyi ayarlarsınız |
|---|---|
| Yerel adres | Dinleme adresi (`127.0.0.1` = yalnızca bu bilgisayar, önerilir) ve port (varsayılan `7676`). |
| Klasörler | Yapay zekanın açabileceği proje klasörleri; ilki varsayılandır. **Proje dışına erişim**: Tüm bilgisayar (varsayılan), Listelenen klasörler veya Yalnızca proje. |
| Görünüm ve dil | 47 dil (veya Windows dili), Açık, Koyu veya Sistem tema, günlüğün ne kadar ayrıntılı olduğu. |
| Başlat | Pencere açıldığında sunucuyu ve tüneli başlat (varsayılan açık); Windows ile başlat; simgeyi bildirim alanında tut. |
| Tünel | Tünel sırası, ngrok alan adı ve `ngrok.exe` yolu, kalıcı Cloudflare adresi ve belirteci, gizli yol. |
| Güncellemeler | Güncellemeleri denetle ve başlangıçta denetlenip denetlenmeyeceği (günde en fazla bir kez). |
| Geri yükle | **Varsayılan ayarları geri yükle**: mevcut dosya `devspace.toml.bak-<date-time>` olarak saklanır, gizli yol ise yeni bir tane istemediğiniz sürece korunur. Her bölümün kendi **Varsayılanları geri yükle** bağlantısı da vardır. |

Değişiklikler **Kaydet** ile kaydedilir. Bazıları (port, tünel) **Yeniden başlat** sonrasında uygulanır; pencere bunu size bildirir.

## Tüneller ve sıraları

Yapay zeka uygulaması bulutta çalışır, bu yüzden bilgisayarınıza giden genel bir HTTPS adresine ihtiyaç duyar. DevSpace tünelleri listenin üstünden başlayarak dener ve çalışan ilkini kullanır:

![Tünel sırası](../docs/img/en-tunnels-dark.png)

| Tünel | Adres | Gereksinimi |
|---|---|---|
| Kalıcı Cloudflare adresi | Kendi ana bilgisayar adınız, hiç değişmez | Cloudflare üzerinde bir alan adı ve Cloudflare Zero Trust'tan bir tünel belirteci; `tools` içinde `cloudflared.exe`. Cloudflare'de tünelin hizmetini `http://127.0.0.1:7677` (yerel port + 1) olarak ayarlayın. |
| **ngrok (önerilen)** | Ücretsiz sabit alan adınız, hiç değişmez | Ücretsiz bir ngrok hesabı, `tools` içinde `ngrok.exe`, `ngrok config add-authtoken` ile kaydedilmiş authtoken ve Ayarlar içinde alan adı. |
| Hızlı Cloudflare tüneli | Rastgele, her başlatmada yenisi | `tools` içinde `cloudflared.exe`. Hesap gerekmez. |
| pinggy | Rastgele, her başlatmada yenisi | `ssh.exe` (Windows'a dahil). Hesap gerekmez; ücretsiz oturumların süresi sınırlıdır. |

Sabit bir adres önemlidir: rastgele adresle her yeniden başlatmadan sonra yeni adresi yapay zeka uygulamanıza yapıştırmanız gerekir. Bu yüzden ücretsiz sabit alan adlı ngrok önerilir. Bir tüneli atlamak için işaretini kaldırın, sırayı değiştirmek için okları kullanın ya da DevSpace'i yalnızca yerel tutmak için `devspace.toml` içinde `provider = 'off'` ayarlayın.

Tünel koptuğunda (uyku, ağ değişikliği, sağlayıcının sınırı), DevSpace bunu fark eder ve yeniden bağlanır; gerekirse bir sonraki tünele geçer.

## ChatGPT, Claude ve Gemini'yi bağlama

Pencereden **MCP sunucu adresi** adresini kopyalayın. Adres şöyle görünür: `https://name.ngrok-free.app/mcp/<secret>`. Bunu yapay zeka uygulamanıza uzak bir MCP sunucusu olarak ekleyin. DevSpace, Streamable HTTP taşıma yöntemini kullanır ve oturum açma (OAuth) gerektirmez.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer mode'u açın, ardından Create → adresi yapıştırın → Authentication: none.
- **Claude** (claude.ai veya masaüstü uygulaması): Settings → Connectors → Add custom connector → adresi yapıştırın.
- **Gemini**: Gemini CLI, MCP sunucularına bağlanır (`settings.json` içinde `"httpUrl"`). Bu metin yazılırken Gemini web uygulamasında özel bağlayıcılar yoktu.

DevSpace, ChatGPT ile test edilmiştir. Claude ve Gemini aynı MCP standardını izler ancak henüz DevSpace ile test edilmemiştir.

Yapay zeka uygulamalarındaki menü adları sürüme ve dile göre farklılık gösterebilir.

## Yapay zeka neler yapabilir

Yapay zeka, proje klasörlerinizden birini çalışma alanı olarak açar ve ardından şu araçları kullanır:

| Araç | Ne yapar |
|---|---|
| `open_workspace`, `open_default_workspace` | Bir proje klasörünü açar (ve içindeki `AGENTS.md` / `CLAUDE.md` dosyasını okur). |
| `read`, `write`, `edit` | Dosyaları okur, yazar, bölümlerini değiştirir. |
| `mkdir`, `move`, `ls` | Klasör oluşturur, taşır veya yeniden adlandırır, listeler. |
| `grep`, `glob` | İçerik ve dosya adlarında arama yapar. |
| `bash`, `bash_jobs` | Komutları çalıştırır (varsayılan PowerShell; seçerseniz cmd, pwsh veya bash), uzun olanları arka planda da çalıştırır ve bunları pencereden durdurabilirsiniz. |

## Güvenlik

- **Gizli yol.** Genel adres `/mcp/<secret>` ile biter. Bu olmadan tünel üzerinden gelen istekler `404` alır. Tünel adresini bulan yabancıları dışarıda tutar. Tam adresi bir parola gibi değerlendirin. Sızarsa Ayarlar içinde **Yeni oluştur** düğmesine tıklayın ve yeni adresi yapay zeka uygulamanıza yapıştırın.
- **Tüm diske erişim varsayılandır.** "Tüm bilgisayar" modunda yapay zeka, diskinizdeki herhangi bir klasörü okuyabilir ve yazabilir; yalnızca açık proje ile sınırlı değildir. Kimlik bilgisi depoları (SSH anahtarları, tarayıcı parolaları ve benzerleri) ile DevSpace'in kendi ayarları her zaman engellenir. Erişimi sınırlamak için **Listelenen klasörler** veya **Yalnızca proje** seçin. Projenin dışındaki her erişim `.devspace-state\outside-access.log` dosyasına kaydedilir. Bu ayrıca yapay zekânın DevSpace'in başlattığı programları değiştirebilmesi (örneğin `tools\ngrok.exe`) ve komutları kullanıcı haklarınızla çalıştırabilmesi anlamına gelir; bu yüzden yalnızca güvendiğiniz yapay zeka uygulamaları ve sohbetleriyle kullanın.
- **Tünel trafiğinin kendi portu vardır.** Tüneller, `127.0.0.1` üzerindeki ayrı bir porta yönlendirir (yerel port + 1, varsayılan `7677`). Oraya gelen her şey internetten gelmiş sayılır ve başlıkları ne olursa olsun gizli yol gerektirir. Yerel port yalnızca bu bilgisayardaki programlara yanıt verir; yönlendirme başlıkları içeren veya tekrarlanan bir `Host` başlığı olan tünel programlarından gelen istekler reddedilir ya da uzak kabul edilir. Bu bağlantı noktası kendiliğinden asla değişmez: kullanımdaysa DevSpace başlamaz ve bunu kullanan programı adıyla belirtir. Pencere ve konsol tünel bağlantı noktasını gösterir.
- **DevSpace'in kendi sırları engellidir.** `devspace.toml` ve her kopyası (örneğin `devspace.toml.bak-...`), `.devspace-state` klasörü ve `cloudflare-tunnel.json` dosya araçlarıyla, hangi klasörde ve hangi erişim modunda olursa olsun okunamaz veya değiştirilemez.
- **Gizli yolu kapatmak**, tünel kuruluyken onay ister ve kapalı kaldığı sürece pencere kırmızı bir uyarı gösterir.
- **Komutlar sizin adınıza çalışır.** `bash` aracı komutları Windows hesabınızın yetkileriyle çalıştırır. Yalnızca güvendiğiniz yapay zeka uygulamalarını bağlayın ve günlüğü izleyin.
- **Yalnızca yerel.** `provider = 'off'` ile dışarıdan hiçbir şeye erişilemez; sunucu `127.0.0.1` adresini dinler.

## Güncellemeler

**Ayarlar → Güncellemeler → Güncellemeleri denetle** bu deponun [GitHub sürümlerine](https://github.com/snakex21/devspace-go/releases) bakar. "DevSpace başladığında denetle (günde en fazla bir kez)" açıkken (varsayılan), günde en fazla bir kez bakar ve yalnızca bildirir; siz tıklamadan hiçbir şey kurulmaz.

**İndir ve kur** `devspace-gui.exe`, `devspace.exe` ve `SHA256SUMS` dosyalarını indirir ve her iki dosyayı sağlama toplamlarıyla denetler. Bir toplam eşleşmezse hiçbir şey değişmez. Ardından DevSpace kapanır, dosyalarını değiştirir, önceki dosyaları `.old` olarak saklar ve yeniden başlar. **Yenilikler** sürüm notlarını gösterir. **Önceki sürüme dön** `.old` dosyalarını geri getirir.

`devspace.toml` dosyanıza ve `.devspace-state` klasörünüze bir güncelleme dokunmaz. Linux ve macOS'ta otomatik güncelleme yoktur: yeni paketi Releases sayfasından indirin.

## Sorun giderme

| Sorun | Ne yapmalı |
|---|---|
| "Port 7676 is in use" | Portu başka bir program kullanıyor. Pencere adını gösterir; Ayarlar içinde başka bir port seçin veya o programı kapatın. Başka bir DevSpace ise Devral kullanın. |
| Tünel başlamıyor | Günlüğü kontrol edin (Bağlantı filtresi). ngrok için: `ngrok.exe` `tools` içinde mi, authtoken kaydedildi mi, alan adı doğru mu? DevSpace bir sonraki tüneli dener. |
| Yapay zeka uygulaması bağlanamıyor | Adresi yeniden kopyalayın (gizli yolunuzla bitmelidir), durumun "Çalışıyor" olduğunu ve tünelin "ngrok — çalışıyor" gösterdiğini kontrol edin. Rastgele bir tünelde adres her başlatmada değişir. |
| Yeniden başlattıktan sonra adres değişti | Sabit bir tünel kullanın: sabit alan adlı ngrok veya kalıcı bir Cloudflare adresi. |
| Ayarlar bozuldu | Ayarlar → Geri yükle → Varsayılan ayarları geri yükle. Eski dosya `devspace.toml.bak-...` olarak kalır. |
| DevSpace çöktü | Kendiliğinden yeniden başlar ve bir dahaki sefere kısa bir rapor gösterir. Tam günlük `.devspace-state\logs` içindedir. |

## Kaynak koddan derleme

DevSpace 3, [Zig](https://ziglang.org) 0.15.2 ile yazılmıştır ve başka bağımlılığı yoktur.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd`, `tools\` içindeki sabitlenmiş derleyiciyi çalıştırır (bkz. [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI ve dayanıklılık testleri `tests\` içindedir; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ve [docs/RESILIENCE.md](../docs/RESILIENCE.md) tasarımı ve test sonuçlarını açıklar.

3.0'dan önceki sürümler Go ile yazılmıştı. Bu kod git geçmişinde bulunur (geçişten önceki etiket veya commit); DevSpace 3 eski `.devspace\config.json` dosyasını bir kez okur ve ondan `devspace.toml` yazar.

Birlikte gelen parçaların lisansları için [NOTICE.md](../NOTICE.md) dosyasına bakın.

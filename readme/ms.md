# DevSpace

**Biarkan ChatGPT, Claude atau aplikasi AI lain bekerja dalam projek di komputer anda sendiri.**

DevSpace ialah pelayan MCP tempatan yang kecil untuk Windows (dengan tetingkap), dan untuk Linux dan macOS (program konsol, eksperimental). Aplikasi AI anda menyambung kepadanya melalui terowong awam dan kemudian boleh membaca, mencari, menyunting dan menjalankan kod dalam folder tempatan anda. Fail kekal di komputer anda dan tiada apa-apa dimuat naik ke perkhidmatan tambahan: DevSpace hanya membuka terowong dan menjawab permintaan daripada aplikasi AI.

![Tetingkap DevSpace, sedang berjalan](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [bahasa lain](../README.md)

## Kandungan

- [Mula pantas](#mula-pantas)
- [Linux dan macOS (eksperimental)](#linux-dan-macos-eksperimental)
- [Menaik taraf dari DevSpace 2.x](#menaik-taraf-dari-devspace-2x)
- [Tetingkap](#tetingkap)
- [Tetapan](#tetapan)
- [Terowong dan susunannya](#terowong-dan-susunannya)
- [Menyambung ChatGPT, Claude dan Gemini](#menyambung-chatgpt-claude-dan-gemini)
- [Apa yang AI boleh lakukan](#apa-yang-ai-boleh-lakukan)
- [Keselamatan](#keselamatan)
- [Kemas kini](#kemas-kini)
- [Penyelesaian masalah](#penyelesaian-masalah)
- [Membina daripada sumber](#membina-daripada-sumber)

## Mula pantas

1. Muat turun `devspace-gui.exe` dari [Releases](https://github.com/snakex21/devspace-go/releases) dan letakkannya dalam folder sendiri, contohnya `C:\DevSpace`. `devspace.exe` ialah pelayan yang sama tanpa tetingkap, untuk konsol.
2. Untuk alamat awam yang tetap, daftar akaun ngrok percuma di [ngrok](https://ngrok.com). Letakkan `ngrok.exe` dalam folder `tools` di sebelah DevSpace, jalankan `ngrok config add-authtoken <your token>` sekali, dan salin domain statik percuma anda (contohnya `name.ngrok-free.app`) daripada papan pemuka ngrok.
3. Klik dua kali `devspace-gui.exe`. Pada permulaan pertama, ia menulis `devspace.toml` yang berkomen di sebelahnya dan memulakan pelayan serta terowong.
4. Dalam **Tetapan**, tambahkan folder projek anda dan tampal domain ngrok, kemudian klik **Simpan** dan **Mulakan semula**.
5. Klik **Salin** di sebelah "Alamat pelayan MCP" dan tambahkan alamat itu dalam aplikasi AI anda (lihat [Menyambung](#menyambung-chatgpt-claude-dan-gemini)).

Tiada pemasang atau baris arahan diperlukan. Semua tetapan ada dalam tetingkap dan dalam `devspace.toml`; kedua-duanya kekal segerak.

## Linux dan macOS (eksperimental)

Sejak 3.1 setiap keluaran juga mempunyai pakej konsol: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) dan `devspace-macos-x64.tar.gz` (Intel). Ia pelayan yang sama dengan alat dan terowong yang sama seperti `devspace.exe`, tanpa tetingkap: tetapan ada dalam `devspace.toml`. Pakej ini dibina dan diuji secara automatik di GitHub, tetapi belum banyak digunakan pada komputer sebenar, jadi sila laporkan masalah.

1. Muat turun pakej untuk sistem anda dan `SHA256SUMS` dari [Releases](https://github.com/snakex21/devspace-go/releases), semak (`sha256sum -c SHA256SUMS --ignore-missing`, pada macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) dan nyahmampatkannya: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` dan, jika alat nyahmampat anda kehilangan mod, `chmod +x devspace`. Pada macOS program itu tidak dinotarikan; jika macOS enggan membukanya, jalankan `xattr -d com.apple.quarantine devspace` (hanya untuk fail yang sumnya telah anda semak).
3. Jalankan `./devspace`. Pada permulaan pertama ia menulis `devspace.toml` berkomen ke `~/.config/devspace/` pada Linux (`$XDG_CONFIG_HOME/devspace` jika ditetapkan) atau `~/Library/Application Support/DevSpace/` pada macOS, dengan keadaannya dalam `.devspace-state` di sebelahnya, dan memulakan pelayan serta terowong. Untuk persediaan mudah alih, letakkan `devspace.toml` di sebelah program: maka folder itu digunakan. `--config FILE` memilih fail lain.
4. Program terowong: pasang `ngrok` atau `cloudflared` (dalam `PATH` anda) atau letakkannya dalam folder `tools` di sebelah program atau di sebelah `devspace.toml`; pinggy menggunakan `ssh` (OpenSSH).
5. Sunting `devspace.toml` (folder projek di bawah `[workspaces]`, domain ngrok di bawah `[tunnel.ngrok]`), kemudian hentikan DevSpace dengan Ctrl+C dan mulakannya semula. Salin alamat pelayan MCP dari kotak dalam konsol ke aplikasi AI anda (lihat [Menyambung](#menyambung-chatgpt-claude-dan-gemini)).

Yang berbeza daripada Windows:

- Alat `bash` menjalankan shell log masuk anda `bash -l` (atau `sh` jika tiada bash); PowerShell 7 (`pwsh`) dengan `shell = 'powershell'`.
- Akses penuh juga menyekat stor kunci dan keyring (`~/Library/Keychains`, `~/.local/share/keyrings`), profil pelayar dan folder tetapan DevSpace sendiri. `devspace.toml` dan fail keadaan hanya boleh dibaca oleh anda.
- Apabila arahan dihentikan, semua yang dimulakannya turut dihentikan, kecuali program yang sengaja meninggalkan sesinya (daemon, `setsid`).
- Tiada kemas kini automatik: muat turun pakej baharu dan gantikan program.
- Permulaan bersama sistem tidak dibina dalam. Jika anda mahukannya, gunakan perkhidmatan pengguna systemd pada Linux (`~/.config/systemd/user/devspace.service` dengan `ExecStart=/path/to/devspace` dan `Restart=on-failure`, kemudian `systemctl --user enable --now devspace`) atau LaunchAgent dengan `KeepAlive` pada macOS.

## Menaik taraf dari DevSpace 2.x

**DevSpace 3.0.0 hanya untuk Windows ketika itu.** Dari 3.1, Linux dan macOS mempunyai pakej konsol di atas (eksperimental); anda juga boleh terus menggunakan DevSpace 2.x di sana.

1. Tutup DevSpace 2.x.
2. Letakkan `devspace-gui.exe` (dan `devspace.exe` jika anda menggunakan konsol) dalam folder DevSpace lama anda, atau dalam folder baharu, dan klik dua kali `devspace-gui.exe`.
3. **Tampal alamat baharu dalam aplikasi AI anda.** DevSpace 2.x tidak mempunyai laluan rahsia, jadi alamat dalam aplikasi AI anda berakhir dengan `/mcp` dan tidak lagi berfungsi melalui terowong. Salin **Alamat pelayan MCP** yang baharu dari tetingkap (ia berakhir dengan `/mcp/<secret>`) dan gantikan alamat lama dalam aplikasi AI: alih keluar penyambung lama dan tambah yang baharu dengan alamat ini.

Tetapan anda dibawa bersama: pada permulaan pertama, DevSpace 3 membaca `.devspace\config.json` lama sekali (folder, port, mod akses, terowong, domain ngrok) dan menulis `devspace.toml`. Folder `tools` (`ngrok.exe`, `cloudflared.exe`) digunakan seperti dahulu. Jika anda menggunakan alamat Cloudflare kekal, tujukannya ke port terowong yang baharu (lihat [Terowong](#terowong-dan-susunannya)).

## Tetingkap

**Ikhtisar** memaparkan:

- **Alamat pelayan MCP**: alamat awam dengan laluan rahsia. Ia disembunyikan sehingga anda mengklik **Tunjuk**; **Salin** menyalinnya;
- **Terowong** yang digunakan dan keadaannya;
- **Alamat tempatan** (`http://127.0.0.1:7676/mcp`) dan fail tetapan;
- **Mula**, **Henti** dan **Mulakan semula**, serta **Bagaimana untuk menyambung?**;
- **Log**: satu baris untuk setiap panggilan alat yang dibuat AI (apa, di mana, hasil dan masa), ditambah mesej sambungan dan ralat. Tapis dengan Semua / Alat / Sambungan / Ralat, atau carinya.

![Cara menyambung](../docs/img/en-help.png)

Jika DevSpace lain sudah berjalan pada port yang sama (contohnya versi konsol), tetingkap akan memberitahu dan menawarkan **Ambil alih** atau **Lihat sahaja**.

DevSpace boleh dimulakan bersama Windows (pintasan dalam folder Startup) dan boleh berada di kawasan pemberitahuan. Ikon dulang menunjukkan keadaan, dan menunya mempunyai Tunjukkan, Salin alamat, Mulakan semula dan Keluar.

## Tetapan

![Tetapan](../docs/img/en-settings-dark.png)

| Bahagian | Apa yang anda tetapkan |
|---|---|
| Alamat tempatan | Alamat dengar (`127.0.0.1` = hanya komputer ini, disyorkan) dan port (lalai `7676`). |
| Folder | Folder projek yang boleh dibuka oleh AI; yang pertama ialah lalai. **Akses di luar projek**: Seluruh komputer (lalai), Folder yang disenaraikan, atau Projek sahaja. |
| Rupa dan bahasa | 47 bahasa (atau bahasa Windows), tema Cerah, Gelap atau Sistem, betapa terperinci log itu. |
| Mula | Mulakan pelayan dan terowong apabila tetingkap dibuka (lalai dihidupkan); mulakan dengan Windows; kekalkan ikon di kawasan pemberitahuan. |
| Terowong | Susunan terowong, domain ngrok dan laluan `ngrok.exe`, alamat Cloudflare kekal dan tokennya, laluan rahsia. |
| Kemas kini | Semak kemas kini, dan sama ada hendak menyemak semasa permulaan (paling kerap sekali sehari). |
| Pulihkan | **Pulihkan tetapan lalai**: fail semasa disimpan sebagai `devspace.toml.bak-<tarikh-masa>`, dan laluan rahsia kekal kecuali anda meminta yang baharu. Setiap bahagian juga mempunyai pautan **Pulihkan lalai** sendiri. |

Perubahan disimpan dengan **Simpan**. Sebahagian daripadanya (port, terowong) berkuat kuasa selepas **Mulakan semula**; tetingkap akan memberitahu anda.

## Terowong dan susunannya

Aplikasi AI berjalan dalam awan, jadi ia memerlukan alamat HTTPS awam yang menuju ke komputer anda. DevSpace mencuba terowong dari atas senarai dan menggunakan yang pertama berfungsi:

![Susunan terowong](../docs/img/en-tunnels-dark.png)

| Terowong | Alamat | Apa yang diperlukan |
|---|---|---|
| Alamat Cloudflare kekal | Hostname anda sendiri, tidak pernah berubah | Domain di Cloudflare dan token terowong daripada Cloudflare Zero Trust; `cloudflared.exe` dalam `tools`. Dalam Cloudflare, tetapkan perkhidmatan terowong kepada `http://127.0.0.1:7677` (port tempatan + 1). |
| **ngrok (disyorkan)** | Domain statik percuma anda, tidak pernah berubah | Akaun ngrok percuma, `ngrok.exe` dalam `tools`, authtoken yang disimpan dengan `ngrok config add-authtoken`, dan domain dalam Tetapan. |
| Terowong Cloudflare pantas | Rawak, baharu pada setiap permulaan | `cloudflared.exe` dalam `tools`. Tiada akaun. |
| pinggy | Rawak, baharu pada setiap permulaan | `ssh.exe` (dibina dalam Windows). Tiada akaun; sesi percuma ada had masa. |

Alamat yang stabil penting: dengan alamat rawak, anda perlu menampal alamat baharu dalam aplikasi AI setiap kali dimulakan semula. Sebab itulah ngrok dengan domain statik percuma ialah pilihan yang disyorkan. Nyahtanda terowong untuk melangkaunya, gunakan anak panah untuk menukar susunan, atau tetapkan `provider = 'off'` dalam `devspace.toml` untuk mengekalkan DevSpace setempat sahaja.

Apabila terowong terputus (tidur, perubahan rangkaian, had pembekal), DevSpace perasan dan menyambung semula, beralih ke terowong seterusnya jika perlu.

## Menyambung ChatGPT, Claude dan Gemini

Salin **Alamat pelayan MCP** dari tetingkap. Ia kelihatan seperti `https://name.ngrok-free.app/mcp/<secret>`. Tambahkannya ke aplikasi AI anda sebagai pelayan MCP jauh. DevSpace menggunakan pengangkutan Streamable HTTP dan tidak memerlukan log masuk (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → hidupkan Developer mode, kemudian Create → tampal alamat → Authentication: none.
- **Claude** (claude.ai atau aplikasi desktop): Settings → Connectors → Add custom connector → tampal alamat.
- **Gemini**: Gemini CLI menyambung ke pelayan MCP (`"httpUrl"` dalam `settings.json`-nya). Aplikasi web Gemini tidak mempunyai penyambung tersuai ketika panduan ini ditulis.

Nama menu dalam aplikasi AI mungkin berbeza mengikut versi dan bahasa.

DevSpace telah diuji dengan ChatGPT. Claude dan Gemini mengikut piawaian MCP yang sama tetapi belum diuji dengan DevSpace.

## Apa yang AI boleh lakukan

AI membuka salah satu folder projek anda sebagai ruang kerja, kemudian menggunakan alat-alat ini:

| Alat | Fungsi |
|---|---|
| `open_workspace`, `open_default_workspace` | Membuka folder projek (dan membaca `AGENTS.md` / `CLAUDE.md`-nya). |
| `read`, `write`, `edit` | Membaca fail, menulis fail, mengubah sebahagian daripadanya. |
| `mkdir`, `move`, `ls` | Mencipta folder, memindah atau menamakan semula, menyenaraikan. |
| `grep`, `glob` | Mencari kandungan dan nama fail. |
| `bash`, `bash_jobs` | Menjalankan arahan (PowerShell secara lalai; cmd, pwsh atau bash jika anda pilih), juga arahan yang panjang di latar belakang, yang boleh dihentikan dari tetingkap. |

## Keselamatan

- **Laluan rahsia.** Alamat awam berakhir dengan `/mcp/<secret>`. Permintaan melalui terowong tanpanya menerima `404`. Ia menghalang orang asing yang menjumpai alamat terowong anda daripada masuk. Layan alamat penuh seperti kata laluan. Jika ia bocor, klik **Jana baharu** dalam Tetapan dan tampal alamat baharu dalam aplikasi AI.
- **Akses cakera penuh ialah lalai.** Dengan "Seluruh komputer", AI boleh membaca dan menulis mana-mana folder pada pemacu anda, bukan sahaja projek yang dibuka. Stor bukti kelayakan (kunci SSH, kata laluan pelayar dan seumpamanya) serta tetapan DevSpace sendiri sentiasa disekat. Untuk mengehadkan akses, pilih **Folder yang disenaraikan** atau **Projek sahaja**. Setiap akses di luar projek direkodkan dalam `.devspace-state\outside-access.log`. Ini juga bermakna AI boleh mengubah program yang dimulakan DevSpace (contohnya `tools\ngrok.exe`) dan menjalankan arahan dengan hak pengguna anda, jadi gunakannya hanya dengan aplikasi AI dan sembang yang anda percayai.
- **Trafik terowong mempunyai port sendiri.** Terowong memajukan ke port berasingan pada `127.0.0.1` (port tempatan + 1, lalai `7677`). Apa-apa yang tiba di sana dianggap datang dari internet dan memerlukan laluan rahsia, tidak kira apa yang dinyatakan dalam header-nya. Port tempatan hanya menjawab program di komputer ini; permintaan daripada program terowong, dengan header pemajuan atau header `Host` yang berulang, ditolak atau dianggap jauh. Port ini tidak pernah beralih dengan sendirinya: jika sudah digunakan, DevSpace tidak akan bermula dan akan menamakan program yang menggunakannya. Tetingkap dan konsol menunjukkan port terowong.
- **Rahsia DevSpace sendiri disekat.** `devspace.toml` dan setiap salinannya (contohnya `devspace.toml.bak-...`), folder `.devspace-state` dan `cloudflare-tunnel.json` tidak boleh dibaca atau diubah melalui alat fail, dalam mana-mana folder dan dalam mana-mana mod akses.
- **Mematikan laluan rahsia** apabila terowong sudah disediakan memerlukan pengesahan, dan tetingkap memaparkan amaran merah selagi ia kekal dimatikan.
- **Arahan dijalankan sebagai anda.** Alat `bash` menjalankan arahan dengan hak akaun Windows anda. Sambungkan hanya aplikasi AI yang anda percayai, dan pantau log.
- **Setempat sahaja.** Dengan `provider = 'off'`, tiada apa-apa boleh dicapai dari luar; pelayan mendengar pada `127.0.0.1`.

## Kemas kini

**Tetapan → Kemas kini → Semak kemas kini** menyemak [keluaran GitHub](https://github.com/snakex21/devspace-go/releases) repositori ini. Dengan "Semak apabila DevSpace dimulakan (paling kerap sekali sehari)" dihidupkan (lalai), ia menyemak paling kerap sekali sehari dan hanya memberitahu; tiada apa-apa dipasang tanpa klik anda.

**Muat turun dan pasang** memuat turun `devspace-gui.exe`, `devspace.exe` dan `SHA256SUMS`, serta menyemak kedua-dua fail itu dengan jumlah semakan. Jika jumlah tidak sepadan, tiada apa-apa berubah. Jika sepadan, DevSpace menutup diri, menggantikan failnya, menyimpan fail lama sebagai `.old`, dan dimulakan semula. **Apa yang baharu** memaparkan nota keluaran. **Pulihkan versi sebelumnya** memulihkan fail `.old`.

`devspace.toml` dan folder `.devspace-state` anda tidak terjejas oleh kemas kini. Di Linux dan macOS tiada kemas kini automatik: muat turun pakej baharu dari Releases.

## Penyelesaian masalah

| Masalah | Apa yang perlu dibuat |
|---|---|
| "Port 7676 is in use" | Program lain menggunakan port itu. Tetingkap menamakannya; pilih port lain dalam Tetapan, atau tutup program lain. Jika itu DevSpace lain, gunakan Ambil alih. |
| Terowong tidak bermula | Semak log (penapis Sambungan). Untuk ngrok: adakah `ngrok.exe` dalam `tools`, adakah authtoken telah disimpan, adakah domainnya betul? DevSpace kemudian mencuba terowong seterusnya. |
| Aplikasi AI tidak dapat menyambung | Salin semula alamat (ia mesti berakhir dengan laluan rahsia anda), semak keadaan ialah "Berjalan" dan terowong memaparkan "ngrok — berfungsi". Dengan terowong rawak, alamat berubah pada setiap permulaan. |
| Alamat berubah selepas dimulakan semula | Gunakan terowong yang stabil: ngrok dengan domain statik, atau alamat Cloudflare kekal. |
| Tetapan menjadi kacau | Tetapan → Pulihkan → Pulihkan tetapan lalai. Fail lama kekal sebagai `devspace.toml.bak-...`. |
| DevSpace ranap | Ia dimulakan semula dengan sendirinya, dan memaparkan laporan ringkas pada kali seterusnya. Log penuh berada dalam `.devspace-state\logs`. |

## Membina daripada sumber

DevSpace 3 ditulis dalam [Zig](https://ziglang.org) 0.15.2 dan tidak mempunyai kebergantungan lain.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` menjalankan pengkompil yang dipin dari `tools\` (lihat [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI dan ujian daya tahan terdapat dalam `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) dan [docs/RESILIENCE.md](../docs/RESILIENCE.md) menerangkan reka bentuk dan keputusan ujian.

Versi sebelum 3.0 ditulis dalam Go. Kod itu terdapat dalam sejarah git (tag atau commit sebelum pertukaran); DevSpace 3 membaca `.devspace\config.json` lama versi tersebut sekali dan menulis `devspace.toml` daripadanya.

Lihat [NOTICE.md](../NOTICE.md) untuk lesen bahagian yang disertakan.

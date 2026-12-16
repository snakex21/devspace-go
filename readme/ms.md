# DevSpace

[English](../README.md) · [Polski](pl.md) · [bahasa lain](../README.md)

**Biarkan ChatGPT, Claude atau aplikasi AI lain bekerja dalam projek di komputer Windows anda sendiri.**

DevSpace ialah pelayan MCP tempatan yang kecil untuk Windows. Aplikasi AI anda menyambung kepadanya melalui terowong awam dan kemudian boleh membaca, mencari, menyunting dan menjalankan kod dalam folder tempatan anda. Fail kekal pada komputer anda, dan tiada apa-apa dimuat naik ke perkhidmatan tambahan: DevSpace hanya membuka terowong dan menjawab permintaan aplikasi AI.

![Tetingkap DevSpace, sedang berjalan](../docs/img/en-overview-dark.png)

## Kandungan

- [Permulaan pantas](#permulaan-pantas)
- [Tetingkap](#tetingkap)
- [Tetapan](#tetapan)
- [Terowong dan susunannya](#terowong-dan-susunannya)
- [Menyambungkan ChatGPT, Claude dan Gemini](#menyambungkan-chatgpt-claude-dan-gemini)
- [Perkara yang boleh dilakukan AI](#perkara-yang-boleh-dilakukan-ai)
- [Keselamatan](#keselamatan)
- [Kemas kini](#kemas-kini)
- [Penyelesaian masalah](#penyelesaian-masalah)
- [Membina daripada kod sumber](#membina-daripada-kod-sumber)

## Permulaan pantas

1. Muat turun `devspace-gui.exe` daripada [Releases](https://github.com/snakex21/devspace-go/releases) dan letakkannya dalam folder sendiri, contohnya `C:\DevSpace`. `devspace.exe` ialah pelayan yang sama tanpa tetingkap, untuk konsol.
2. Untuk alamat awam yang stabil, dapatkan akaun [ngrok](https://ngrok.com) percuma. Letakkan `ngrok.exe` dalam folder `tools` di sebelah DevSpace, jalankan `ngrok config add-authtoken <your token>` sekali, dan salin domain statik percuma anda (contohnya `name.ngrok-free.app`) daripada papan pemuka ngrok.
3. Klik dua kali `devspace-gui.exe`. Pada permulaan pertama, ia menulis fail `devspace.toml` yang berkomen di sebelahnya dan memulakan pelayan serta terowong.
4. Dalam **Tetapan**, tambah folder projek anda dan tampal domain ngrok, kemudian klik **Simpan** dan **Mulakan semula**.
5. Klik **Salin** di sebelah "Alamat pelayan MCP" dan tambahkan alamat itu dalam aplikasi AI anda (lihat [Menyambung](#menyambungkan-chatgpt-claude-dan-gemini)).

Tiada pemasang dan tiada baris arahan diperlukan. Semua tetapan berada dalam tetingkap dan dalam `devspace.toml`; kedua-duanya kekal segerak.

## Tetingkap

**Ikhtisar** memaparkan:

- **Alamat pelayan MCP**: alamat awam dengan laluan rahsia. Ia disembunyikan sehingga anda klik **Tunjuk**; **Salin** menyalinnya;
- **Terowong** yang digunakan dan statusnya;
- **Alamat tempatan** (`http://127.0.0.1:7676/mcp`) dan fail tetapan;
- **Mula**, **Henti** dan **Mulakan semula**, serta **Bagaimana untuk menyambung?**;
- **Log**: satu baris untuk setiap panggilan alat yang dibuat AI (apa, di mana, hasil dan masa), ditambah mesej sambungan dan ralat. Tapis dengan Semua / Alat / Sambungan / Ralat, atau cariinya.

![Cara menyambung](../docs/img/en-help.png)

Jika DevSpace lain sudah berjalan pada port yang sama (contohnya versi konsol), tetingkap akan memberitahu dan menawarkan **Ambil alih** atau **Lihat sahaja**.

DevSpace boleh dimulakan bersama Windows (pintasan dalam folder Startup anda) dan boleh berada di kawasan pemberitahuan. Ikon dulang menunjukkan status, dan menunya mempunyai Tunjukkan, Salin alamat, Mulakan semula dan Keluar.

## Tetapan

![Tetapan](../docs/img/en-settings-dark.png)

| Bahagian | Yang anda tetapkan |
|---|---|
| Alamat tempatan | Alamat dengar (`127.0.0.1` = hanya komputer ini, disyorkan) dan port (lalai `7676`). |
| Folder | Folder projek yang AI boleh buka; yang pertama ialah lalai. **Akses di luar projek**: Seluruh komputer (lalai), Folder yang disenaraikan atau Projek sahaja. |
| Rupa dan bahasa | 48 bahasa (atau bahasa Windows), tema Cerah, Gelap atau Sistem, dan tahap terperinci log. |
| Mula | Mulakan pelayan dan terowong apabila tetingkap dibuka (lalai hidup); mulakan bersama Windows; kekalkan ikon di kawasan pemberitahuan. |
| Terowong | Susunan terowong, domain ngrok dan laluan `ngrok.exe`, alamat Cloudflare kekal dan tokennya, laluan rahsia. |
| Kemas kini | Semak kemas kini, dan sama ada semak semasa mula (paling banyak sekali sehari). |
| Pulihkan | **Pulihkan tetapan lalai**: fail semasa disimpan sebagai `devspace.toml.bak-<date-time>`, dan laluan rahsia kekal melainkan anda meminta yang baharu. Setiap bahagian juga mempunyai pautan **Pulihkan lalai** sendiri. |

Perubahan disimpan dengan **Simpan**. Sebahagian daripadanya (port, terowong) berkuat kuasa selepas **Mulakan semula**; tetingkap akan memberitahu anda.

## Terowong dan susunannya

Aplikasi AI berjalan di awan, jadi ia memerlukan alamat HTTPS awam yang menuju ke komputer anda. DevSpace mencuba terowong dari bahagian atas senarai dan menggunakan yang pertama berfungsi:

![Susunan terowong](../docs/img/en-tunnels-dark.png)

| Terowong | Alamat | Apa yang diperlukan |
|---|---|---|
| Alamat Cloudflare kekal | Hostname anda sendiri, tidak pernah berubah | Domain pada Cloudflare dan token terowong daripada Cloudflare Zero Trust; `cloudflared.exe` dalam `tools`. |
| **ngrok (disyorkan)** | Domain statik percuma anda, tidak pernah berubah | Akaun ngrok percuma, `ngrok.exe` dalam `tools`, authtoken yang disimpan dengan `ngrok config add-authtoken`, dan domain dalam Tetapan. |
| Terowong Cloudflare pantas | Rawak, baharu setiap kali dimulakan | `cloudflared.exe` dalam `tools`. Tiada akaun. |
| pinggy | Rawak, baharu setiap kali dimulakan | `ssh.exe` (dibina dalam Windows). Tiada akaun; sesi percuma terhad mengikut masa. |

Alamat yang stabil itu penting: dengan alamat rawak, anda perlu menampal alamat baharu ke dalam aplikasi AI selepas setiap mula semula. Sebab itulah ngrok dengan domain statik percuma ialah pilihan yang disyorkan. Nyahtanda terowong untuk melangkaunya, gunakan anak panah untuk menukar susunan, atau tetapkan `provider = 'off'` dalam `devspace.toml` untuk memastikan DevSpace kekal setempat sahaja.

Apabila terowong terputus (tidur, perubahan rangkaian, had pembekal), DevSpace menyedarinya dan menyambung semula, beralih kepada terowong seterusnya jika perlu.

## Menyambungkan ChatGPT, Claude dan Gemini

Salin **Alamat pelayan MCP** daripada tetingkap. Ia kelihatan seperti `https://name.ngrok-free.app/mcp/<secret>`. Tambahkannya dalam aplikasi AI anda sebagai pelayan MCP jauh. DevSpace menggunakan pengangkutan Streamable HTTP dan tidak memerlukan log masuk (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → hidupkan Developer mode, kemudian Create → tampal alamat → Authentication: none.
- **Claude** (claude.ai atau aplikasi desktop): Settings → Connectors → Add custom connector → tampal alamat.
- **Gemini**: Gemini CLI menyambung kepada pelayan MCP (`"httpUrl"` dalam fail `settings.json`-nya). Aplikasi web Gemini tidak mempunyai penyambung tersuai ketika ini ditulis.

Nama menu dalam aplikasi AI mungkin berbeza mengikut versi dan bahasa.

DevSpace telah diuji dengan ChatGPT. Claude dan Gemini mengikut standard MCP yang sama tetapi belum diuji dengan DevSpace.

## Perkara yang boleh dilakukan AI

AI membuka salah satu folder projek anda sebagai ruang kerja, kemudian menggunakan alat-alat ini:

| Alat | Fungsinya |
|---|---|
| `open_workspace`, `open_default_workspace` | Membuka folder projek (dan membaca `AGENTS.md` / `CLAUDE.md`-nya). |
| `read`, `write`, `edit` | Membaca fail, menulisnya, dan menukar sebahagian daripadanya. |
| `mkdir`, `move`, `ls` | Mencipta folder, memindah atau menamakan semula, menyenaraikan. |
| `grep`, `glob` | Mencari kandungan dan nama fail. |
| `bash`, `bash_jobs` | Menjalankan arahan (PowerShell secara lalai; cmd, pwsh atau bash jika anda pilih), juga arahan panjang di latar belakang, yang boleh dihentikan daripada tetingkap. |

## Keselamatan

- **Laluan rahsia.** Alamat awam berakhir dengan `/mcp/<secret>`. Permintaan melalui terowong tanpanya menerima `404`. Ia menghalang orang asing yang menemui alamat terowong anda. Anggap alamat penuh sebagai kata laluan. Jika ia bocor, klik **Jana baharu** dalam Tetapan dan tampal alamat baharu dalam aplikasi AI anda.
- **Akses cakera penuh ialah lalai.** Dengan "Seluruh komputer", AI boleh membaca dan menulis mana-mana folder pada pemacu anda, bukan hanya projek yang dibuka. Stor bukti kelayakan (kunci SSH, kata laluan pelayar dan seumpamanya) serta tetapan DevSpace sendiri sentiasa disekat. Untuk mengehadkan akses, pilih **Folder yang disenaraikan** atau **Projek sahaja**. Setiap akses di luar projek direkodkan dalam `.devspace-state\outside-access.log`.
- **Arahan dijalankan sebagai anda.** Alat `bash` menjalankan arahan dengan hak akaun Windows anda. Hanya sambungkan aplikasi AI yang anda percayai, dan perhatikan log.
- **Setempat sahaja.** Dengan `provider = 'off'`, tiada apa yang boleh dicapai dari luar; pelayan mendengar pada `127.0.0.1`.

## Kemas kini

**Tetapan → Kemas kini → Semak kemas kini** menyemak [keluaran GitHub](https://github.com/snakex21/devspace-go/releases) repositori ini. Dengan "Semak apabila DevSpace dimulakan (paling kerap sekali sehari)" dihidupkan (lalai), ia menyemak paling banyak sekali sehari dan hanya memberitahu; tiada apa-apa dipasang tanpa klik anda.

**Muat turun dan pasang** memuat turun `devspace-gui.exe`, `devspace.exe` dan `SHA256SUMS`, dan menyemak kedua-dua fail dengan jumlah semak. Jika jumlah semak tidak sepadan, tiada apa yang berubah. Kemudian DevSpace ditutup, menggantikan failnya, menyimpan yang lama sebagai `.old` dan dimulakan semula. **Apa yang baharu** memaparkan nota keluaran. **Pulihkan versi sebelumnya** mengembalikan fail `.old`.

`devspace.toml` dan folder `.devspace-state` anda tidak terjejas oleh kemas kini.

## Penyelesaian masalah

| Masalah | Apa yang perlu dilakukan |
|---|---|
| "Port 7676 is in use" | Program lain menggunakan port itu. Tetingkap menamakannya; pilih port lain dalam Tetapan, atau tutup program lain. Jika ia DevSpace lain, gunakan Ambil alih. |
| Terowong tidak bermula | Semak log (tapisan Sambungan). Untuk ngrok: adakah `ngrok.exe` dalam `tools`, adakah authtoken disimpan, adakah domain betul? DevSpace kemudian akan mencuba terowong seterusnya. |
| Aplikasi AI tidak dapat menyambung | Salin semula alamat (ia mesti berakhir dengan laluan rahsia anda), pastikan statusnya "Berjalan", dan terowong menunjukkan "ngrok — berfungsi". Dengan terowong rawak, alamat berubah setiap kali dimulakan. |
| Alamat berubah selepas mula semula | Gunakan terowong yang stabil: ngrok dengan domain statik, atau alamat Cloudflare kekal. |
| Tetapan telah rosak | Tetapan → Pulihkan → Pulihkan tetapan lalai. Fail lama kekal sebagai `devspace.toml.bak-...`. |
| DevSpace terhempas | Ia dimulakan semula sendiri, dan kali seterusnya memaparkan laporan ringkas. Log penuh berada dalam `.devspace-state\logs`. |

## Membina daripada kod sumber

DevSpace 3 ditulis dalam [Zig](https://ziglang.org) 0.15.2 dan tidak mempunyai kebergantungan lain.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` menjalankan pengkompil yang dipin daripada `tools\` (lihat [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Ujian GUI dan ketahanan terdapat dalam `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) dan [docs/RESILIENCE.md](../docs/RESILIENCE.md) menerangkan reka bentuk dan hasil ujian.

Versi sebelum 3.0 ditulis dalam Go. Kod itu berada dalam sejarah git (tag atau commit sebelum pertukaran); DevSpace 3 membaca fail `.devspace\config.json` lama sekali dan menulis `devspace.toml` daripadanya.

Lihat [NOTICE.md](../NOTICE.md) untuk lesen bahagian yang disertakan.

# Cara menjalankan JagaJalur

Panduan untuk panitia. Dua cara: klik dua kali, atau manual lewat terminal.

Hasil akhirnya sama: aplikasi terbuka di `http://localhost:3000`, API di
`http://127.0.0.1:4000`, dan Anda dapat akun untuk masuk.

---

## Yang dibutuhkan

| Perangkat | Versi | Kenapa |
|---|---|---|
| Git | terbaru | mengambil dua repository |
| Node.js | 24 (minimal 20) | menjalankan API dan aplikasi |
| Python | 3.12 | worker yang mengambil data gunung |
| PostgreSQL | 18 + PostGIS 3 | database |
| Bash | Git Bash / WSL di Windows | skrip setup |
| openssl | terbaru | membuat kunci acak |

Pasang sekali, lalu tidak perlu diulang.

**macOS**

```bash
brew install node@24 python@3.12 postgresql@18 postgis gitleaks
```

**Linux (Debian/Ubuntu)**

```bash
sudo apt install postgresql-18 postgresql-18-postgis-3 python3.12 python3.12-venv openssl
# Node 24 dari https://nodejs.org
```

**Windows**

1. Git for Windows: <https://git-scm.com/download/win> — ini sekaligus memasang
   Git Bash, yang dipakai skrip setup. Paling mudah.
2. Node 24: <https://nodejs.org>
3. Python 3.12: <https://python.org>
4. PostgreSQL 18 + PostGIS: <https://www.postgresql.org/download/windows/>

Atau satu blok di PowerShell sebagai Administrator:

```powershell
winget install Git.Git
winget install OpenJS.NodeJS.LTS
winget install Python.Python.3.12
winget install PostgreSQL.PostgreSQL.18
```

PostGIS tidak termasuk di paket PostgreSQL. Jalankan **Application Stack Builder**
dari Start Menu, pilih PostgreSQL 18, centang PostGIS 3.x. Lalu tutup dan buka lagi
Git Bash supaya `psql` dan `python` terbaca.

Alternatif Windows: WSL 2 (`wsl --install`), lalu ikuti langkah Linux di dalam WSL.

---

## Cara 1 — klik dua kali

| Sistem | Berkas | Cara |
|---|---|---|
| Windows | `START-JAGAJALUR.bat` | klik dua kali |
| macOS | `START-JAGAJALUR.command` | klik dua kali |

Keduanya menjalankan `scripts/bootstrap.sh`, yang melakukan tujuh langkah:

1. **cek dependency project** — mencetak status setiap alat, lalu memasang yang
   kurang lewat `winget` (Windows), `brew` (macOS) atau `apt` (Linux), dan memeriksa
   ulang. Kalau ada yang tidak bisa dipasang otomatis, ia berhenti dan memberi
   perintah manualnya
2. meng-clone `jagajalur-backend` (branch `nimoja`) dan `jagajalur-frontend` ke
   `~/jagajalur` — branch `nimoja` dipakai karena skrip setup ada di sana
3. memasang dependency backend (venv Python + `npm ci` di `services/api`)
4. membuat `.env` berisi kunci acak, lalu mengisi database (69 gunung, 48 potongan
   zona, 114 kejadian, 3 gerbang, 3 jalur)
5. memasang dependency frontend dan menulis `.env.local`
6. menyalakan API, worker, dan aplikasi, lalu menunggu sampai ketiganya menjawab
7. mencetak alamat dan akun login

Contoh keluaran langkah 1:

```
[1/7] Cek dependency project

  CEK DEPENDENCY PROJECT

      git        OK             v2.47.1
      node       OK             v24.19.0
      python     OK             python 3.12
      postgresql OK             18.7 (Homebrew)
      openssl    OK             OpenSSL 3.5.1
      gitleaks   TIDAK ADA      opsional, hanya untuk pemeriksaan keamanan

  Semua dependency siap.
```

Kalau ada yang belum terpasang, baris itu berubah menjadi `TIDAK ADA` lalu
`TERPASANG` setelah dipasang. Yang tidak bisa dipasang otomatis (PostGIS di Windows)
akan dijelaskan perintahnya.

Aman dijalankan berkali-kali. Database yang sudah terisi tidak dihapus, dan
`.env` yang sudah ada tidak ditimpa.

### Yang muncul di akhir

```
  JagaJalur is running

    Buka aplikasi   http://localhost:3000
    API langsung    http://127.0.0.1:4000/healthz

    Login gerbang   uji-gerbang@contoh.test
    Password        <kata sandi acak>

    Log backend     ~/jagajalur/logs/backend.log
    Log frontend    ~/jagajalur/logs/frontend.log
    Hentikan semua  bash ~/jagajalur/stop.sh
```

Browser biasanya terbuka sendiri. Kalau tidak, buka `http://localhost:3000`.

Untuk mematikan semuanya:

```bash
bash ~/jagajalur/stop.sh
```

---

## Cara 2 — manual

```bash
mkdir -p ~/jagajalur && cd ~/jagajalur

git clone https://github.com/Nandra-png/jagajalur-backend.git
git clone https://github.com/Nandra-png/jagajalur-frontend.git

cd jagajalur-backend
bash scripts/bootstrap.sh
```

`bootstrap.sh` mengerjakan langkah 1 sampai 7 di atas, sama seperti klik dua kali.

Kalau ingin menjalankan sendiri tanpa bootstrap:

```bash
# backend
cd ~/jagajalur/jagajalur-backend
python3.12 -m venv .venv
.venv/bin/pip install -r services/worker/requirements-dev.txt
(cd services/api && npm ci)
bash scripts/gen-env.sh
bash scripts/db-setup.sh
bash scripts/db-reset.sh --yes
bash scripts/dev-backend.sh          # terminal 1

# frontend
cd ~/jagajalur/jagajalur-frontend
npm ci
cp .env.example .env.local           # lalu isi tiga kunci
BACKEND_URL=http://127.0.0.1:4000 npm run dev
```

Tiga kunci di `.env.local` wajib diisi; aplikasi menolak jalan tanpanya.
Buat dengan `openssl rand -base64 32`.

---

## Akun untuk masuk

Database uji berisi dua akun:

| Akun | Peran | Bisa apa |
|---|---|---|
| `uji-gerbang@contoh.test` | pengelola | melihat papan, memutuskan, mendaftarkan rombongan |
| `uji-ops@contoh.test` | ops | melihat papan dan kesehatan sistem, tidak bisa memutuskan |

Kata sandinya **acak** dan dibuat saat setup pertama. Tersimpan di:

```
~/jagajalur-private/demo-credentials.txt      (macOS, Linux, WSL)
%USERPROFILE%\jagajalur-private\demo-credentials.txt   (Windows)
```

Berkas itu sengaja di luar kedua repository, jadi tidak akan ter-commit dan tidak
ikut terkirim ke mana pun. Kalau ingin kata sandi sendiri:

```bash
cd ~/jagajalur/jagajalur-backend/services/api
node scripts/hash-password.mjs            # masukkan sandi baru, dapat hash
psql -d jagajalur -c "UPDATE org_user SET pw_hash = '<hash>' WHERE email = 'uji-gerbang@contoh.test';"
```

---

## Kalau ada masalah

| Gejala | Sebab | Perbaikan |
|---|---|---|
| `Git Bash tidak ditemukan` | Git belum terpasang | pasang Git for Windows, klik ulang |
| `setup: psql not found` | PostgreSQL belum terpasang | pasang, atau set `PGBIN=/path/ke/bin` |
| `PostgreSQL is not running` | servis mati | macOS: `brew services start postgresql@18`; Linux: `sudo systemctl start postgresql`; Windows: Services → postgresql |
| `The API did not answer in 45 s` | API gagal start | baca `~/jagajalur/logs/backend.log` |
| `The frontend did not answer in 90 s` | kompilasi lambat atau gagal | baca `~/jagajalur/logs/frontend.log` |
| Login ditolak | kata sandi beda dengan file kredensial | lihat bagian akun di atas |
| Halaman menampilkan "DATA CONTOH" | `BACKEND_URL` kosong di `.env.local` | isi `BACKEND_URL=http://127.0.0.1:4000`, restart |
| Papan menandai semua data "basi" | memang begitu | lihat catatan di bawah |
| Port 3000 atau 4000 terpakai | proses lama masih hidup | `bash ~/jagajalur/stop.sh`, jalankan ulang |

---

## Catatan penting untuk demo

**Data berasal dari arsip MAGMA 10 Desember 2026.** Worker berjalan dalam mode
`fixtures`, jadi setiap gunung tampil dengan penanda **basi** beserta tanggal
aslinya. Itu keadaan yang sebenarnya, bukan kerusakan: aplikasi memang dirancang
menolak menyembunyikan data tua.

**JagaJalur bukan kanal peringatan resmi PVMBG.** Atribusi ini tercetak di papan,
di kartu rombongan, dan di halaman dampak. Jangan dihapus saat demo.

**Mode live MAGMA** tidak dinyalakan oleh `bootstrap.sh`, karena butuh kredensial
kontes dan memakai kuota 4 500 panggilan/hari. Untuk mencoba satu kali:

```bash
cd ~/jagajalur/jagajalur-backend
bash scripts/probe-magma.sh
```

Login MAGMA dibatasi satu kali per 61 menit. Menjalankannya dua kali beruntun
akan ditolak, dan itu memang aturan API-nya.

---

## Berkas yang dibuat saat setup

| Berkas | Isi |
|---|---|
| `~/jagajalur/jagajalur-backend/.env` | kunci database dan sesi backend |
| `~/jagajalur/jagajalur-frontend/.env.local` | kunci sesi dan `BACKEND_URL` |
| `~/jagajalur-private/demo-credentials.txt` | akun demo |
| `~/jagajalur/logs/` | log kedua server |
| `~/jagajalur/stop.sh` | mematikan semua |

Semuanya di luar repository kecuali dua berkas `.env`, yang sudah masuk
`.gitignore` dan tidak akan ikut ter-commit.
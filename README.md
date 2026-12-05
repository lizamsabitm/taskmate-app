# TaskMate — Aplikasi Manajemen Tugas Kelompok Mahasiswa

**TaskMate** adalah aplikasi kolaborasi manajemen tugas kelompok berbasis *client-server* yang dirancang untuk membantu mahasiswa membagi sub-tugas secara terstruktur, menetapkan Penanggung Jawab (*PIC*), memantau persentase progres secara *real-time*, berdiskusi per sub-tugas, serta menerima notifikasi penugasan dan pengingat *deadline*.

---

## Fitur Utama

* **Autentikasi & Manajemen Sesi:** Registrasi akun mahasiswa (Nama, NIM, Email, Password) dan login aman berbasis **JWT (JSON Web Token)** serta enkripsi kata sandi **bcrypt**.
* **Ruang Kerja Kelompok & Kode Undangan:** Pembuat kelompok otomatis menjadi **PIC Kelompok (Admin)** dan mendapatkan kode undangan unik berformat `KLP-XXXX` untuk dibagikan kepada anggota.
* **Kontrol Hak Akses Berbasis Peran (*Role-Based Access Control*):**
  * **PIC Kelompok (Admin):** Membuat & membagikan sub-tugas baru, menunjuk PIC tugas, mengedit/menghapus tugas secara langsung, serta menyetujui atau menolak pengajuan penghapusan tugas dari anggota.
  * **PIC Tugas (Anggota Penanggung Jawab):** Mengubah status pengerjaan (`TO DO` $\rightarrow$ `PROSES` $\rightarrow$ `SELESAI`), mengedit detail tugas miliknya, dan mengajukan permintaan hapus tugas kepada PIC Kelompok.
  * **Penanganan Anggota Keluar:** Jika anggota keluar dari kelompok, seluruh tugas yang dipegangnya otomatis dilepas (`PIC = null`) dan menandai peringatan kepada PIC Kelompok untuk menunjuk pengganti.
* **Kalkulasi Progres Otomatis & Filter Tugas:** Menghitung persentase penyelesaian kelompok secara otomatis berdasarkan rasio sub-tugas berstatus `SELESAI`, dilengkapi filter **"Tugas Saya"**.
* **Ruang Diskusi Kontekstual:** Kolom komentar di setiap sub-tugas untuk diskusi dan berbagi tautan hasil kerja (Google Docs, GitHub, dll.).
* **Notifikasi & Pengingat *Deadline* Otomatis:** Notifikasi *in-app* untuk penugasan baru, persetujuan hapus tugas, dan pengingat otomatis mendekati tenggat waktu.

---

## Arsitektur & Teknologi (*Tech Stack*)

| Lapisan | Teknologi |
| :--- | :--- |
| **Frontend (Mobile & Web)** | Flutter, Dart, Provider, Dio (HTTP + Interceptor), Shared Preferences, Material Design 3 |
| **Backend (REST API)** | Node.js, Express.js, JSON Web Token (JWT), bcryptjs, node-cron |
| **Database & ORM** | PostgreSQL (Supabase), Prisma ORM |

---

## Struktur Direktori Proyek

```text
aplikasi-tugas-kelompok/
├── backend/                 # Server REST API (Express.js + Prisma)
│   ├── prisma/
│   │   └── schema.prisma    # Definisi 6 model tabel relasional
│   ├── middleware/          # Middleware autentikasi JWT
│   ├── routes/              # Endpoint Auth, Groups, Tasks, Comments, Notifications
│   ├── index.js             # Entry point server & scheduler deadline
│   └── package.json
├── frontend/                # Aplikasi Client (Flutter Android & Web)
│   ├── assets/icon/         # Aset ikon peluncur aplikasi TaskMate
│   ├── lib/
│   │   ├── screens/         # Halaman Auth, Dashboard, Detail Kelompok, Notifikasi
│   │   ├── services/        # Konfigurasi Dio & endpoint API (api_service.dart)
│   │   └── main.dart
│   └── pubspec.yaml
└── README.md
```

---

## Panduan Menjalankan Proyek Secara Lokal

### Prasyarat
* **Node.js** (v18 atau lebih baru)
* **Flutter SDK** (v3.x atau lebih baru)
* Akun & database **PostgreSQL** (Supabase atau PostgreSQL lokal)

### 1. Konfigurasi & Menjalankan Backend
1. Masuk ke direktori `backend` dan pasang dependensi:
   ```bash
   cd backend
   npm install
   ```
2. Buat file `.env` di dalam folder `backend/` dan isi variabel lingkungan berikut:
   ```env
   DATABASE_URL="postgresql://USER:PASSWORD@HOST:PORT/DATABASE?pgbouncer=true"
   DIRECT_URL="postgresql://USER:PASSWORD@HOST:PORT/DATABASE"
   JWT_SECRET="ganti_dengan_kunci_rahasia_jwt_anda"
   PORT=3000
   ```
3. Sinkronkan skema Prisma ke database dan jalankan server:
   ```bash
   npx prisma generate
   npx prisma db push
   npx nodemon index.js
   ```
   Server akan berjalan pada `http://localhost:3000`.

### 2. Konfigurasi & Menjalankan Frontend
1. Buka terminal baru, masuk ke direktori `frontend`, dan unduh paket Flutter:
   ```bash
   cd frontend
   flutter pub get
   ```
2. Sesuaikan alamat IP server backend pada `frontend/lib/services/api_service.dart` (untuk pengujian di perangkat Android fisik, ganti dengan alamat IPv4 lokal komputer pada jaringan Wi-Fi yang sama):
   ```dart
   static const String baseUrl = kIsWeb
       ? 'http://localhost:3000/api'
       : '[http://192.168.1.15:3000/api](http://192.168.1.15:3000/api)';
   ```
3. Jalankan aplikasi di browser Chrome atau perangkat Android:
   ```bash
   # Menjalankan di Web (Chrome)
   flutter run -d chrome

   # Menjalankan di Perangkat Android (via USB Debugging)
   flutter run
   ```

---

## Ringkasan Endpoint API Utama

| Method | Endpoint | Hak Akses | Deskripsi |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/auth/register` | Publik | Registrasi pengguna baru |
| `POST` | `/api/auth/login` | Publik | Login dan mendapatkan token JWT |
| `GET` | `/api/groups` | Autentikasi | Mengambil daftar kelompok pengguna beserta persentase progres |
| `POST` | `/api/groups` | Autentikasi | Membuat kelompok baru dan menghasilkan kode undangan |
| `POST` | `/api/groups/join` | Autentikasi | Bergabung ke kelompok menggunakan kode undangan |
| `DELETE` | `/api/groups/:groupId/leave` | Autentikasi | Keluar dari kelompok (melepas status PIC pada tugas terkait) |
| `POST` | `/api/groups/:groupId/tasks` | PIC Kelompok | Membuat sub-tugas baru dan menunjuk PIC |
| `PATCH` | `/api/tasks/:taskId` | PIC Kelompok / Tugas | Memperbarui status, detail tugas, atau mengajukan/menyetujui hapus |
| `DELETE` | `/api/tasks/:taskId` | PIC Kelompok | Menghapus sub-tugas secara permanen |
| `POST` | `/api/tasks/:taskId/comments` | Anggota Kelompok | Menambahkan komentar diskusi pada sub-tugas |
| `GET` | `/api/notifications` | Autentikasi | Mengambil daftar notifikasi pengguna |

---

## Pengembang

* **Nama:** Lizam Sabit Mafaiz
* **NIM:** 24051214106
* **Program Studi:** Sistem Informasi — Universitas Negeri Surabaya (UNESA)
* **Mata Kuliah:** Pemrograman Aplikasi Bergerak
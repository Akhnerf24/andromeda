# andromeda

Aplikasi Flutter multi-platform (Android, iOS, Web, dan Desktop) untuk operasional distribusi pelumas, terintegrasi dengan **Supabase** (PostgreSQL + Storage) serta penyimpanan lokal untuk dokumen PDF dan video.

---

## Fitur Utama

Aplikasi memiliki layar kunci **PIN (4 digit)** sebelum masuk ke **4 menu utama** pada Bottom Navigation Bar:

### 1. Master Produk
- CRUD produk lengkap (`Produk Motor`, `Produk Mobil`, `Produk Industri`, jenis `Oli Mesin` / `Oli Gear`) dengan tampilan responsif (kartu mobile & tabel desktop).
- Ringkasan jumlah produk ramping dan filter cepat kategori/jenis serta pencarian instan.
- **Auto-SKU di Database**: kode SKU disembunyikan dari seluruh UI dan dibuat otomatis oleh fungsi & trigger PostgreSQL (`public.generate_product_sku` / `trg_products_auto_sku`) saat tambah produk baru.
- **Foto Produk**: upload ke Supabase Storage (`product-images`) dan pratinjau lightbox dengan zoom/pan.
- **PDF Spesifikasi Produk (Hybrid)**: upload ke Supabase Storage (`product-specs`), di-cache otomatis ke penyimpanan lokal saat pertama dibuka agar cepat & offline, dan dilengkapi pembaca PDF in-app dengan **Zoom In / Zoom Out** (tombol `+/-`, reset, serta pinch-to-zoom & pan).
- Ekspor JSON ke clipboard dan sinkronisasi 16 data awal katalog tanpa menimpa foto/PDF yang sudah di-upload.

### 2. Sheet Order
- Form order responsif untuk bengkel dengan pilihan **Jenis Produk** (filter otomatis daftar produk agar hanya kategori terpilih yang muncul).
- **Integrasi Peta (OpenStreetMap)**: pemilihan titik lokasi bengkel via GPS/peta dan tautan `Cek Lokasi` pada riwayat.
- **Tautan WhatsApp Langsung**: nomor telepon yang diinput dapat langsung diklik untuk membuka chat WhatsApp (dari form, riwayat, maupun pratinjau).
- **Tanda Tangan Digital**: tanda tangan Penjual (`Androfa`) dan Pembeli dengan nama pembeli yang otomatis mengikuti **Nama Pemilik** saat buat maupun edit.
- Riwayat order, pencarian, edit, hapus, salin ringkasan, pratinjau dokumen, dan **export PDF** resmi berlogo.
- *Skema diskon telah dipindahkan ke menu Invoice agar kalkulasi komersial terpusat pada penagihan.*

### 3. Sales Invoice
- Dua pilihan pembuatan: **Buat Invoice Baru** atau **Ambil dari Sheet Order** (seluruh kolom tetap editable).
- Informasi pelanggan dilengkapi field **No. Rekening** pemilik toko (tersimpan di Supabase, tampil di pratinjau, ringkasan, & PDF).
- **Status Invoice**: `Belum Lunas` (default), `Sebagian`, `Lunas` (mencatat `paid_at`), `Dibatalkan`, serta status **`Jatuh Tempo`** otomatis jika melewati tanggal jatuh tempo — dilengkapi filter status & tombol cepat `Tandai Lunas` pada riwayat, serta badge di pratinjau & PDF.
- Dropdown **Satuan**: `Botol` (default), `Galon`, `Pail`, `Drum`.
- **Tanggal Kirim** (default hari ini) dan **Tanggal Jatuh Tempo** opsional (jika kosong maka transaksi dianggap **Cash**).
- Kolom **Keterangan** terisi otomatis (`Cash` atau `Tempo X hari`) berdasarkan selisih tanggal kirim dan jatuh tempo (tetap editable).
- Baris jumlah menggunakan format **`Jumlah >>>> X Item`**.
- **Skema Diskon Otomatis** (`Cash` = `Tanggal Jatuh Tempo` kosong):
  - `< Rp 1.000.000` : `0%`
  - `Rp 1.000.000 – Rp 7.999.999` : **`1%`** (Cash), `0%` (Tempo)
  - `Rp 8.000.000 – Rp 16.999.999` : **`3%`** (Cash: 2% + 1%), **`2%`** (Tempo)
  - `≥ Rp 17.000.000` : **`5%`** (Cash), **`2%`** (Tempo)
- Tanda tangan digital (`Hormat Kami, / Marketing` & `Customer`), link WhatsApp, riwayat tersimpan di Supabase, salin ringkasan, pratinjau, dan **export PDF**.

### 4. Media Video
- Upload video dari perangkat dan simpan **permanen secara lokal** (`<appDocDir>/media_videos/` + `index.json`) agar dapat diputar kembali secara offline tanpa download berulang.
- Pencarian judul/keterangan/nama file dan ringkasan total ukuran penyimpanan lokal.
- Pemutar video in-app dengan kontrol play/pause, seek bar, mute, dan mode **Full Screen** (mendukung double-tap & rotasi landscape/portrait).
- *Catatan: penyimpanan file video lokal permanen didukung penuh pada Android, iOS, dan Desktop. Pada Web ditampilkan pemberitahuan keterbatasan filesystem browser.*

---

## Teknologi & Paket Utama

- **Flutter** (`>=3.13.0`) & **Dart** (`>=3.1.4 <4.0.0`)
- **Backend**: `supabase_flutter` (PostgreSQL 17 & Supabase Storage)
- **Peta & Lokasi**: `flutter_map`, `latlong2`, `geolocator`, `http`
- **Dokumen & PDF**: `pdf`, `printing`
- **Media & File**: `image_picker`, `file_picker`, `video_player`, `path_provider`, `path`
- **Integrasi Eksternal**: `url_launcher` (WhatsApp & OpenStreetMap)

---

## Struktur Proyek

```text
andromeda_v1/
├── assets/
│   └── images/
│       ├── c_logo.png
│       └── c_invoice_logo.png
├── lib/
│   ├── main.dart
│   ├── config/
│   │   └── supabase_config.dart
│   ├── data/
│   │   └── master_data.dart
│   ├── models/
│   │   ├── invoice.dart
│   │   ├── media_video.dart
│   │   ├── product.dart
│   │   └── sheet_order.dart
│   ├── repositories/
│   │   ├── invoice_repository.dart
│   │   ├── product_repository.dart
│   │   └── sheet_order_repository.dart
│   ├── screens/
│   │   ├── home_shell_screen.dart
│   │   ├── invoice_screen.dart
│   │   ├── master_data_screen.dart
│   │   ├── media_screen.dart
│   │   └── sheet_order_screen.dart
│   ├── services/
│   │   ├── local_media_repository.dart
│   │   ├── local_media_storage_io.dart
│   │   ├── local_media_storage_stub.dart
│   │   ├── spec_pdf_cache_io.dart
│   │   ├── spec_pdf_cache_service.dart
│   │   └── spec_pdf_cache_stub.dart
│   ├── utils/
│   │   ├── formatters.dart
│   │   ├── invoice_pdf.dart
│   │   ├── sheet_order_pdf.dart
│   │   └── whatsapp_launcher.dart
│   └── widgets/
│       ├── c_logo.dart
│       ├── image_viewer_dialog.dart
│       ├── invoice_preview_dialog.dart
│       ├── map_location_picker_dialog.dart
│       ├── pdf_spec_viewer_dialog.dart
│       ├── product_detail_sheet.dart
│       ├── product_form_dialog.dart
│       ├── product_image_avatar.dart
│       ├── sheet_order_preview_dialog.dart
│       ├── signature_pad_field.dart
│       ├── video_player_controller_factory.dart
│       ├── video_player_controller_io.dart
│       ├── video_player_controller_stub.dart
│       └── video_player_dialog.dart
└── test/
    └── widget_test.dart
```

---

## Skema Database & Storage (Supabase)

### Tabel (`public`)
- **`products`** — master produk (`id`, `sku`, `brand`, `category`, `series`, `product_type`, `name`, `viscosity`, `api_spec`, `unit_volume`, `volume_in_liters`, `units_per_pack`, `pack_unit`, `packing`, `harga_net`, `notes`, `image_url`, `spec_pdf_url`, `spec_pdf_name`, `is_active`, timestamps).
- **`sheet_orders`** & **`sheet_order_items`** — header & detail order bengkel (termasuk lokasi peta, `product_category`, nama pemilik, tanda tangan digital, dan snapshot `units_per_pack`).
- **`invoices`** & **`invoice_items`** — header & detail sales invoice (termasuk relasi opsional ke `sheet_orders`, identitas PT, tanggal kirim/jatuh tempo, keterangan tempo, satuan barang, diskon, grand total, dan tanda tangan digital).

### Fungsi & Trigger
- `public.generate_product_sku(p_category text)` — membuat kode SKU otomatis berurutan (`CL-MTR-XXX`, `CL-MBL-XXX`, `CL-IND-XXX`) menggunakan `pg_advisory_xact_lock`.
- `trg_products_auto_sku` (`BEFORE INSERT ON public.products`) — mengisi `sku` otomatis bila kosong.
- Trigger `updated_at` pada `products`, `sheet_orders`, dan `invoices`.

### Storage Buckets
- **`product-images`** (publik, maks. 5 MB, gambar JPG/PNG/WebP/GIF)
- **`product-specs`** (publik, maks. 10 MB, khusus `application/pdf`)

---

## Menjalankan Proyek

### 1. Prasyarat
- Flutter SDK `>=3.13.0` (Dart `>=3.1.4 <4.0.0`)
- Proyek Supabase aktif dengan tabel & storage bucket sesuai bagian di atas.

### 2. Instalasi Dependensi
```bash
cd andromeda_v1
flutter pub get
```

### 3. Konfigurasi Supabase (Opsional Override)
Nilai default berada di `lib/config/supabase_config.dart`. Anda dapat menimpanya saat build/run menggunakan `--dart-define`:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key>
```

### 4. Pengujian & Analisis Kode
```bash
flutter analyze
flutter test
```

### 5. Build Aplikasi
```bash
# Android APK
flutter build apk --release

# Web
flutter build web --release
```

---

## Catatan Produksi & Rekomendasi Pengembangan Lanjutan

Saat ini aplikasi masih berjalan tanpa autentikasi pengguna (`RLS` publik untuk kebutuhan internal awal). Sebelum *go production* skala korporasi, disarankan menambahkan:

1. **Autentikasi & RBAC** (`Supabase Auth` + manajemen role `Super Admin`, `Admin Finance/Gudang`, `Sales`, `Viewer` serta pengetatan policy RLS per role/cabang).
2. **Transaksi Atomik (Postgres RPC)** untuk simpan/ubah `Sheet Order` & `Invoice`, validasi diskon di sisi server, dan auto-numbering dokumen di level database.
3. **Audit Log & Soft Delete** (`deleted_at`) untuk jejak perubahan data finansial.
4. **Migrasi Tanda Tangan ke Storage Privat** (memindahkan string `base64` dari kolom tabel ke bucket privat agar query daftar lebih ringan).
5. **Master Pelanggan & Pelacakan Piutang (AR)** (`invoice_payments`, status `Belum Lunas / Sebagian / Lunas / Jatuh Tempo`).
6. **Sinkronisasi Video Cloud + Cache Lokal** (upload terpusat admin dengan CDN/object storage) jika materi video perlu dibagikan otomatis ke seluruh perangkat sales.

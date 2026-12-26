import 'package:flutter/services.dart';

const List<String> _indonesianMonths = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Memformat bilangan bulat ke format ribuan Indonesia, contoh: `73.082`.
String formatNumberId(int value) {
  final isNegative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return isNegative ? '-$buffer' : buffer.toString();
}

/// Memformat angka menjadi Rupiah, contoh: `Rp 73.082`.
String formatRupiah(int? value, {bool withPrefix = true, String emptyLabel = '-'}) {
  if (value == null) return emptyLabel;
  final formatted = formatNumberId(value);
  return withPrefix ? 'Rp $formatted' : formatted;
}

/// Memformat jumlah dus dengan rapi, contoh: `5 dus` atau `5,25 dus`.
String formatDus(double dus) {
  final rounded = (dus * 100).round() / 100;
  if (rounded == rounded.roundToDouble()) {
    return '${rounded.toInt()} dus';
  }
  final text = rounded
      .toStringAsFixed(2)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '')
      .replaceAll('.', ',');
  return '$text dus';
}

/// Memformat persen diskon, contoh: `1%`, `3%`, `5%`, `2,5%`.
String formatPercent(double percent) {
  final rounded = (percent * 100).round() / 100;
  if (rounded == rounded.roundToDouble()) {
    return '${rounded.toInt()}%';
  }
  return '${rounded.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll('.', ',')}%';
}

/// Memformat ukuran file dalam byte menjadi B / KB / MB / GB.
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// Memformat tanggal ke bahasa Indonesia, contoh: `7 Desember 2026`.
String formatTanggalIndonesia(DateTime date) {
  final month = _indonesianMonths[date.month - 1];
  return '${date.day} $month ${date.year}';
}

/// Memformat tanggal ke ISO date (`YYYY-MM-DD`) untuk kolom Postgres `date`.
String formatIsoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Menghasilkan nomor order unik sederhana, contoh: `SO-20261224-4821`.
String generateOrderNumber([DateTime? now]) {
  final dt = now ?? DateTime.now();
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final suffix = (dt.microsecondsSinceEpoch % 10000).toString().padLeft(4, '0');
  return 'SO-$y$m$d-$suffix';
}

/// Generator kode SKU otomatis (sinkron dengan fungsi Postgres
/// `public.generate_product_sku`), contoh: `CL-MTR-009`, `CL-MBL-010`, `CL-IND-001`.
String generateProductSku(
  String categoryCodePrefix,
  Iterable<String> existingSkus,
) {
  final prefix = categoryCodePrefix.trim().toUpperCase().isEmpty
      ? 'PRD'
      : categoryCodePrefix.trim().toUpperCase();
  final pattern = RegExp('^CL-${RegExp.escape(prefix)}-(\\d+)\$');
  final normalizedSet = existingSkus.map((s) => s.trim().toUpperCase()).toSet();

  var maxNum = 0;
  for (final sku in normalizedSet) {
    final match = pattern.firstMatch(sku);
    if (match != null) {
      final numPart = int.tryParse(match.group(1) ?? '');
      if (numPart != null && numPart > maxNum) {
        maxNum = numPart;
      }
    }
  }

  var nextNum = maxNum + 1;
  var candidate = 'CL-$prefix-${nextNum.toString().padLeft(3, '0')}';
  while (normalizedSet.contains(candidate)) {
    nextNum++;
    candidate = 'CL-$prefix-${nextNum.toString().padLeft(3, '0')}';
  }
  return candidate;
}

/// Menormalisasi nomor telepon Indonesia ke format digit WhatsApp (`628...`).
/// Mengembalikan `null` jika nomor tidak memiliki digit yang memadai.
String? normalizePhoneForWhatsApp(String? rawPhone) {
  if (rawPhone == null) return null;
  var digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty || digits.length < 7) return null;

  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  }
  if (digits.startsWith('0')) {
    digits = '62${digits.substring(1)}';
  } else if (digits.startsWith('8')) {
    digits = '62$digits';
  }
  return digits;
}

/// Membangun tautan WhatsApp (`https://wa.me/...`) dari nomor telepon.
String? buildWhatsAppUrl(String? rawPhone, {String? message}) {
  final normalized = normalizePhoneForWhatsApp(rawPhone);
  if (normalized == null) return null;
  if (message != null && message.trim().isNotEmpty) {
    final encoded = Uri.encodeComponent(message.trim());
    return 'https://wa.me/$normalized?text=$encoded';
  }
  return 'https://wa.me/$normalized';
}

/// Mengurai string angka (menghapus titik/koma/spasi/Rp) menjadi integer.
int? parseIntDigits(String? raw) {
  if (raw == null) return null;
  final cleaned = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (cleaned.isEmpty) return null;
  return int.tryParse(cleaned);
}

/// Formatter input angka yang otomatis menyisipkan titik pemisah ribuan
/// setiap 3 digit (format Rupiah Indonesia), contoh: `1050768` -> `1.050.768`.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  const ThousandsSeparatorInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    // Hitung berapa digit berada sebelum posisi kursor baru agar kursor tetap presisi.
    final rawCursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final digitsBeforeCursor = newValue.text
        .substring(0, rawCursor)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;

    // Hilangkan nol di depan kecuali nilainya memang "0".
    final normalizedDigits = digitsOnly.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final removedLeadingZeros = digitsOnly.length - normalizedDigits.length;
    final adjustedDigitsBeforeCursor =
        (digitsBeforeCursor - removedLeadingZeros).clamp(0, normalizedDigits.length);

    final formatted = _groupDigits(normalizedDigits);

    // Cari posisi indeks di string terformat yang sesuai dengan jumlah digit sebelum kursor.
    var newCursor = 0;
    var seenDigits = 0;
    while (newCursor < formatted.length && seenDigits < adjustedDigitsBeforeCursor) {
      if (formatted[newCursor] != '.') {
        seenDigits++;
      }
      newCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }

  String _groupDigits(String digits) {
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

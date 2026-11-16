import 'package:flutter/material.dart';

/// Pemetaan `iconKey` (disimpan di data) ke ikon Material.
/// Semua ikon ditulis konstan supaya tree-shaking ikon tetap jalan saat build.
const Map<String, IconData> kIcons = {
  // Pengeluaran pribadi
  'makan': Icons.restaurant_rounded,
  'transport': Icons.directions_bus_rounded,
  'kos': Icons.home_rounded,
  'jajan': Icons.local_cafe_rounded,
  'belanja': Icons.shopping_bag_rounded,
  'pendidikan': Icons.school_rounded,
  'hiburan': Icons.sports_esports_rounded,
  'kesehatan': Icons.favorite_rounded,
  'tagihan': Icons.receipt_long_rounded,
  // Pemasukan pribadi
  'uang_saku': Icons.card_giftcard_rounded,
  'gaji': Icons.work_rounded,
  'freelance': Icons.laptop_mac_rounded,
  // Usaha
  'penjualan': Icons.storefront_rounded,
  'jasa': Icons.handyman_rounded,
  'bahan': Icons.inventory_2_rounded,
  'karyawan': Icons.groups_rounded,
  'sewa': Icons.apartment_rounded,
  'listrik': Icons.bolt_rounded,
  'ongkir': Icons.local_shipping_rounded,
  'promosi': Icons.campaign_rounded,
  // Dompet
  'cash': Icons.payments_rounded,
  'bank': Icons.account_balance_rounded,
  'ewallet': Icons.phone_iphone_rounded,
  'other': Icons.wallet_rounded,
  // Tabungan
  'laptop': Icons.laptop_rounded,
  'liburan': Icons.flight_takeoff_rounded,
  'darurat': Icons.health_and_safety_rounded,
  'motor': Icons.two_wheeler_rounded,
  // Umum
  'lainnya': Icons.more_horiz_rounded,
  'transfer': Icons.swap_horiz_rounded,
};

IconData iconFor(String key) => kIcons[key] ?? Icons.circle_outlined;

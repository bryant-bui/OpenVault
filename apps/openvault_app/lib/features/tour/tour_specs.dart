import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/tour_coachmark_overlay.dart';

/// Stitch Tour 1–9 (134–142) + Vault+ Tour 1–4 (143–146), verbatim VI copy.
/// EN is a translation of the same steps. The Vault+ step 1 Stitch text says
/// "đổi mã PIN"; design-system.md forbids legacy PIN terminology for Vault+,
/// so it reads "đổi mật khẩu chính" here.
class OpenVaultTourSpecs {
  static List<TourStepSpec> mobileTour(bool isVi) => [
        TourStepSpec(
          id: 'context-filters',
          icon: Symbols.tune,
          alignment: Alignment.topCenter,
          title: isVi ? 'Bộ lọc ngữ cảnh' : 'Context Filters',
          description: isVi
              ? 'Lọc nhanh tài khoản theo Công việc, Cá nhân, Tài chính hoặc Cần xử lý.'
              : 'Quickly filter accounts by Work, Personal, Finance, or Needs Attention.',
        ),
        TourStepSpec(
          id: 'security-score-watchtower',
          icon: Symbols.radar,
          alignment: Alignment.topCenter,
          title: isVi ? 'Điểm an toàn & Watchtower' : 'Safety Score & Watchtower',
          description: isVi
              ? 'Chạm để kiểm tra mật khẩu yếu, trùng lặp và cảnh báo rò rỉ.'
              : 'Tap to check weak or reused passwords and breach alerts.',
        ),
        TourStepSpec(
          id: 'search-swipe-right',
          icon: Symbols.swipe_right,
          alignment: Alignment.center,
          title: isVi ? 'Tìm kiếm & Vuốt phải' : 'Search & Swipe Right',
          description: isVi
              ? 'Vuốt phải hoặc chạm thanh tìm kiếm để tra cứu, tạo mật khẩu và quét QR 2FA.'
              : 'Swipe right or tap the search bar to look up items, generate passwords, and scan 2FA QR codes.',
        ),
        TourStepSpec(
          id: 'favorites-2fa',
          icon: Symbols.star,
          alignment: Alignment.center,
          title: isVi ? 'Yêu Thích & 2FA 1 chạm' : 'Favorites & 1-Tap 2FA',
          description: isVi
              ? 'Sao chép nhanh tài khoản đã ghim và mã 2FA ngay tại màn hình chính.'
              : 'Quickly copy pinned accounts and 2FA codes right from the home screen.',
        ),
        TourStepSpec(
          id: 'items-vault-plus',
          icon: Symbols.shield_lock,
          alignment: Alignment.bottomCenter,
          title: isVi ? 'Kho Items & Két sắt Vault+' : 'Items Vault & Vault+ Safe',
          description: isVi
              ? 'Chuyển nhanh giữa kho mục thường và két sắt tài liệu mật Vault+.'
              : 'Switch quickly between the regular item vault and the Vault+ document safe.',
        ),
        TourStepSpec(
          id: 'quick-menu',
          icon: Symbols.touch_app,
          alignment: Alignment.bottomRight,
          title: isVi
              ? 'Chạm hoặc Giữ + mở Quick Menu'
              : 'Tap or Hold + for Quick Menu',
          description: isVi
              ? 'Chạm + để thêm mục mới; giữ 1 giây để mở nhanh bộ lọc, tạo mã và quét QR.'
              : 'Tap + to add a new item; hold for 1 second to open filters, the generator, and QR scanning.',
        ),
        TourStepSpec(
          id: 'account-autofill-swipe-left',
          icon: Symbols.swipe_left,
          alignment: Alignment.center,
          title: isVi
              ? 'Vuốt trái mở Tài khoản & Autofill'
              : 'Swipe Left for Account & Autofill',
          description: isVi
              ? 'Vuốt trái để mở Hồ sơ, bật Tự động điền và lưu Khóa khôi phục.'
              : 'Swipe left to open your profile, enable Autofill, and save your Recovery Key.',
        ),
        TourStepSpec(
          id: 'customize-quick-view',
          icon: Symbols.tune,
          alignment: Alignment.topCenter,
          title: isVi ? 'Tùy chỉnh & Xem nhanh' : 'Customize & Quick View',
          description: isVi
              ? 'Chạm Tùy chỉnh để ghim nhóm hay dùng; lướt thẻ để xem nhanh số thẻ và 2FA.'
              : 'Tap Customize to pin frequent groups; swipe the cards to preview card counts and 2FA.',
        ),
        TourStepSpec(
          id: 'folders-add-item',
          icon: Symbols.folder_open,
          alignment: Alignment.bottomCenter,
          title: isVi ? 'Thư mục & Thêm mục mới' : 'Folders & Add New Item',
          description: isVi
              ? 'Gom nhóm theo Thư mục với + Tạo mới, hoặc chạm nút + góc dưới để thêm từ 20+ loại mục.'
              : 'Group items into Folders with + Create, or tap the + button below to add from 20+ item types.',
        ),
      ];

  static List<TourStepSpec> vaultPlusTour(bool isVi) => [
        TourStepSpec(
          id: 'vp-autolock',
          icon: Symbols.lock,
          alignment: Alignment.topCenter,
          title: isVi ? 'Tự khóa phiên & Khóa ngay' : 'Auto-lock & Lock Now',
          description: isVi
              ? 'Vault+ tự khóa lại khi hết đồng hồ đếm ngược. Chạm Khóa bất kỳ lúc nào để đóng két sắt hoặc vào Cài đặt đổi mật khẩu chính.'
              : 'Vault+ locks again when the countdown ends. Tap Lock anytime to close the safe, or open Settings to change the master passphrase.',
        ),
        TourStepSpec(
          id: 'vp-ram-camera',
          icon: Symbols.document_scanner,
          alignment: Alignment.center,
          title: isVi
              ? 'Camera RAM không lưu tạm'
              : 'RAM-Only Private Camera',
          description: isVi
              ? 'Chụp CCCD, hộ chiếu trực tiếp vào bộ nhớ mã hóa RAM—ảnh không bao giờ lưu ra Thư viện ảnh của điện thoại.'
              : 'Capture IDs and passports straight into encrypted RAM—the photo never lands in your phone gallery.',
        ),
        TourStepSpec(
          id: 'vp-filter-view',
          icon: Symbols.grid_view,
          alignment: Alignment.center,
          title: isVi
              ? 'Lọc & Đổi Lưới / Danh sách'
              : 'Filter & Grid / List Toggle',
          description: isVi
              ? 'Lọc nhanh tài liệu theo CCCD, Hộ chiếu, Tài chính hoặc chuyển đổi giữa chế độ xem Lưới trực quan và Danh sách gọn nhẹ.'
              : 'Filter documents by ID, Passport, or Finance, or switch between the visual Grid and compact List views.',
        ),
        TourStepSpec(
          id: 'vp-add-encrypted',
          icon: Symbols.add_photo_alternate,
          alignment: Alignment.bottomCenter,
          title: isVi
              ? 'Thêm tài liệu mã hóa'
              : 'Add Encrypted Documents',
          description: isVi
              ? 'Chạm nút + để chụp ảnh RAM, chọn ảnh từ thư viện, nhập tệp PDF hoặc viết ghi chú nhanh—tất cả đều được mã hóa AES-256.'
              : 'Tap + to capture with the RAM camera, pick gallery photos, import PDFs, or write a quick note—all AES-256 encrypted.',
        ),
      ];
}

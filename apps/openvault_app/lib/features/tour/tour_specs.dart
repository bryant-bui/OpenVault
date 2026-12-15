import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/widgets/tour_coachmark_overlay.dart';

/// 9-step Interactive Mobile App Tour + 4-step Vault+ Tour (matching Stitch Interactive Tour specs).
class OpenVaultTourSpecs {
  static List<TourStepSpec> mobileTour(bool isVi) => [
        TourStepSpec(
          id: 'security-score',
          icon: Symbols.shield,
          alignment: Alignment.topCenter,
          title: isVi ? 'Điểm Bảo Mật Thời Gian Thực' : 'Live Security Score',
          description: isVi
              ? 'Theo dõi sức khỏe mật khẩu, cảnh báo tái sử dụng, HIBP và tên miền giả mạo tại một nơi.'
              : 'Monitor password health, reuse alerts, HIBP breaches, and phishing protection at a glance.',
        ),
        TourStepSpec(
          id: 'favorites-totp',
          icon: Symbols.star,
          alignment: Alignment.center,
          title: isVi ? 'Yêu Thích & 2FA Một Chạm' : 'Favorites & 1-Tap 2FA',
          description: isVi
              ? 'Chạm vào thẻ yêu thích để sao chép mã TOTP 6 chữ số mà không cần mở chi tiết.'
              : 'Tap any starred login card to copy live TOTP codes without opening item details.',
        ),
        TourStepSpec(
          id: 'floating-pill-nav',
          icon: Symbols.dock_to_bottom,
          alignment: Alignment.bottomCenter,
          title: isVi ? 'Thanh Điều Hướng Liquid Glass' : 'Liquid Glass Pill Navigation',
          description: isVi
              ? 'Chuyển nhanh giữa Trang chủ, Két sắt Vault+ và Kho mật khẩu gồm 16 loại mục.'
              : 'Switch effortlessly between Home, isolated Vault+, and Items across 16 item types.',
        ),
        TourStepSpec(
          id: 'radial-quick-menu',
          icon: Symbols.add_circle,
          alignment: Alignment.bottomRight,
          title: isVi ? 'Menu Quạt Nhanh Liquid Glass' : 'Radial Quick Action Menu',
          description: isVi
              ? 'Nhấn giữ nút + để mở nhanh Trình tạo mật khẩu, Quét QR 2FA, Khóa kho hoặc Cài đặt.'
              : 'Long-press the + orb to jump to Password Generator, 2FA QR Scanner, Lock, or Settings.',
        ),
        TourStepSpec(
          id: 'sixteen-item-types',
          icon: Symbols.category,
          alignment: Alignment.center,
          title: isVi ? '16 Loại Dữ Liệu Mã Hóa E2EE' : '16 Encrypted Item Types',
          description: isVi
              ? 'Lưu mật khẩu, thẻ ngân hàng, ví crypto, hộ chiếu, CCCD, SSH key, API và Wi-Fi QR.'
              : 'Store logins, payment cards, crypto wallets, passports, IDs, SSH keys, APIs, and Wi-Fi QR.',
        ),
        TourStepSpec(
          id: '3d-membership-cards',
          icon: Symbols.loyalty,
          alignment: Alignment.center,
          title: isVi ? 'Thẻ Thành Viên 3D & Mã Vạch' : '3D Depth Cards & Barcodes',
          description: isVi
              ? 'Chạm vào thẻ thành viên để lật mặt sau và quét mã vạch / QR trực tiếp tại quầy.'
              : 'Tap membership cards to flip in 3D and present crisp QR/barcodes at checkout.',
        ),
        TourStepSpec(
          id: 'vault-plus-safe',
          icon: Symbols.verified_user,
          alignment: Alignment.center,
          title: isVi ? 'Két Vault+ Tách Biệt' : 'Isolated Vault+ Safe',
          description: isVi
              ? 'Quét tài liệu camera chỉ giữ trong RAM, ảnh và PDF với khóa SafeKey 64-byte độc lập.'
              : 'Keep RAM-only camera scans, photos, and PDFs under an independent 64-byte SafeKey.',
        ),
        TourStepSpec(
          id: 'unified-recovery',
          icon: Symbols.key,
          alignment: Alignment.center,
          title: isVi ? 'Bộ Khôi Phục OVRK Thống Nhất' : 'Unified OVRK Recovery Kit',
          description: isVi
              ? 'Một khóa dự phòng duy nhất bảo vệ cả Kho chính lẫn Vault+ mà không phá vỡ Zero-Knowledge.'
              : 'One printable recovery key rescues both your Main Vault and Vault+ with zero cloud access.',
        ),
        TourStepSpec(
          id: 'appearance-sync',
          icon: Symbols.palette,
          alignment: Alignment.bottomCenter,
          title: isVi ? 'Cá Nhân Hóa & Đồng Bộ Tức Thì' : 'Personalize & Real-Time Sync',
          description: isVi
              ? 'Tùy chỉnh 6 màu chủ đạo, 3 biểu tượng ứng dụng, nền 3D Wave/Grid và đồng bộ delta thông minh.'
              : 'Pick from 6 accent palettes, 3 launcher icons, 3D Wave/Grid canvas, and delta sync.',
        ),
      ];

  static List<TourStepSpec> vaultPlusTour(bool isVi) => [
        TourStepSpec(
          id: 'vp-autolock',
          icon: Symbols.timer,
          alignment: Alignment.topCenter,
          title: isVi ? 'Tự khóa & Khóa ngay' : 'Auto-lock & Instant Lock',
          description: isVi
              ? 'Vault+ tự động khóa sau thời gian chờ và có nút Khóa ngay ở góc trên để bảo vệ tức thì.'
              : 'Vault+ locks automatically after inactivity and offers an instant Lock pill at the top.',
        ),
        TourStepSpec(
          id: 'vp-ram-camera',
          icon: Symbols.photo_camera,
          alignment: Alignment.center,
          title: isVi
              ? 'Camera RAM không lưu tạm'
              : 'RAM-Only Private Camera',
          description: isVi
              ? 'Ảnh chụp giấy tờ được mã hóa thẳng thành OVSF v1 trong RAM và không bao giờ lưu ra Thư viện.'
              : 'Captured document photos encrypt straight to OVSF v1 in RAM without touching system gallery.',
        ),
        TourStepSpec(
          id: 'vp-filter-view',
          icon: Symbols.grid_view,
          alignment: Alignment.center,
          title: isVi
              ? 'Lọc & Đổi Lưới/Danh sách'
              : 'Filter & Grid/List Toggle',
          description: isVi
              ? 'Lọc nhanh theo Yêu thích, Tài liệu, Ảnh, Ghi chú hoặc Thư mục và chuyển đổi Lưới/Danh sách.'
              : 'Filter by Favorites, Docs, Photos, Notes, or Folders and switch between Grid and List.',
        ),
        TourStepSpec(
          id: 'vp-add-encrypted',
          icon: Symbols.add_circle,
          alignment: Alignment.bottomCenter,
          title: isVi
              ? 'Thêm tài liệu mã hóa'
              : 'Add Encrypted Documents',
          description: isVi
              ? 'Nhập PDF, ảnh từ thư viện, chụp Camera RAM hoặc tạo Ghi chú nhanh mã hóa AES-256-GCM.'
              : 'Import PDFs, gallery photos, RAM camera scans, or encrypted quick notes under AES-256-GCM.',
        ),
      ];
}

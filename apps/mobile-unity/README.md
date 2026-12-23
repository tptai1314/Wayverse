# Mobile Client: Unity 6 URP + Cesium for Unity

Đây là dự án Client Di Động dành cho iOS và Android phục vụ trải nghiệm Digital Twin 3D và dẫn đường ngoại tuyến.

## 🛠️ Công Nghệ & Thư Viện Cốt Lõi
- **Unity Engine:** Unity 6 LTS (hoặc 2023.3 LTS).
- **Render Pipeline:** Universal Render Pipeline (URP).
- **Geospatial & 3D Tiles:** `Cesium for Unity` (tải qua Unity Package Manager).
- **Asset Delivery & Caching:** `Unity Addressables` kết hợp nén texture KTX2.
- **Local Storage & Spatial Index:** `sqlite-net` hoặc `Mono.Data.Sqlite` với bảng ảo R*Tree.
- **Indoor Positioning:** Tích hợp Scanner QR Code, Native BLE Plugin cho Android/iOS, bộ đếm bước chân IMU.

## 📁 Cấu Trúc Thư Mục Unity
```
Assets/
├── Scripts/
│   ├── Core/                # Quản lý vòng đời ứng dụng, Event Bus, Service Locator
│   ├── Navigation/          # Thuật toán A* cục bộ, tính toán đường đi, Path Smoother
│   ├── Offline/             # Trình quản lý Manifest, tải AssetBundle, SQLite Database
│   ├── Localization/        # QR Scanner, BLE Receiver, Kalman / Map Matching Filter
│   └── Presentation/        # Camera Controller, Floor Selector, Waypoint Visualizer
├── AddressableAssetsData/   # Cấu hình nhóm AssetBundle tải theo từng tầng/tòa nhà
└── Plugins/                 # Native Android / iOS bridge plugins
```

## 🔄 Luồng Vận Hành Ngoại Tuyến (Offline Flow)
1. Ứng dụng kiểm tra file `manifest.json` từ Server qua API: `GET /api/v1/campuses/{id}/manifest`.
2. So sánh checksum `campus.sqlite` và các bundles cần thiết.
3. Nếu offline hoàn toàn: Mở kết nối SQLite cục bộ tại `Application.persistentDataPath/campus.sqlite`.
4. Tìm kiếm phòng và chạy thuật toán A* ngay trong bộ nhớ C# của thiết bị, đạt độ trễ $< 5\text{ms}$.

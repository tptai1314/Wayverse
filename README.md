# Wayverse: 3D Digital Twin Indoor Navigation Platform

> **Nền tảng Digital Twin & Dẫn đường trong nhà chuẩn công nghiệp (BIM/IFC, 3D Tiles, Unity URP, Offline-First)**
> 
> 🌐 **Repository:** [https://github.com/tptai1314/Wayverse](https://github.com/tptai1314/Wayverse)

[![Architecture](https://img.shields.io/badge/Architecture-Modular%20Monolith-blue.svg)](#kiến-trúc-tổng-thể)
[![BIM Standard](https://img.shields.io/badge/BIM-IFC%204.3%20(ISO%2016739--1:2024)-green.svg)](https://technical.buildingsmart.org/)
[![OGC Standards](https://img.shields.io/badge/OGC-3D%20Tiles%20%7C%20IndoorGML%202.0-orange.svg)](https://www.ogc.org/)
[![Go](https://img.shields.io/badge/Backend-Go%201.23+-00ADD8.svg)](https://go.dev/)
[![Cesium](https://img.shields.io/badge/Web%203D-CesiumJS-1f77b4.svg)](https://cesium.com/platform/cesiumjs/)
[![Unity](https://img.shields.io/badge/Mobile%203D-Unity%206%20URP-black.svg)](https://unity.com/)

---

## 📌 Giới thiệu dự án

Dự án là nền tảng **Digital Twin 3D thương mại** phục vụ quản lý không gian và dẫn đường trong nhà (*Indoor Navigation*) cho các khu phức hợp quy mô lớn: **Trường đại học, Bệnh viện, Khu công nghiệp, Sân bay và Trung tâm thương mại**.

### 3 Trụ cột cốt lõi
1. **Digital Twin chuẩn Open BIM (IFC 4.3):** Không chỉ là mô hình 3D rỗng, hệ thống giữ nguyên định danh phân cấp từ IFC (`GlobalId`) từ Tòa nhà, Tầng, Phòng, Cửa, Cầu thang đến cảm biến IoT vận hành (*Operational Twin*).
2. **Dual-Engine Rendering:** Không ép Web và Mobile dùng chung engine mà tối ưu theo thế mạnh từng nền tảng:
   - **Web:** Next.js + CesiumJS (Geospatial 3D Tiles, streaming LOD, WGS84 coordinates).
   - **Mobile:** Unity 6 URP + Cesium for Unity (Native 3D real-time, Addressables, sensor fusion).
3. **True Offline-First:** Tải trước trọn gói dữ liệu khuôn viên (3D bundle, SQLite metadata + spatial index R*Tree, navigation graph), tiếp tục dẫn đường mượt mà khi mất hoàn toàn kết nối Internet.

---

## 🏛️ Kiến trúc tổng quan

```mermaid
flowchart TB
    subgraph Clients["Tầng Trải Nghiệm Khách Hàng (Clients)"]
        direction LR
        WEB["🌐 Web Portal (Next.js 15 + CesiumJS)<br/>• Campus 3D Tiles & WGS84<br/>• Quản trị bản đồ & Multi-tenant<br/>• Tìm kiếm & Route preview"]
        MOBILE["📱 Mobile App (Unity URP + Cesium for Unity)<br/>• Offline Cache (Addressables + SQLite)<br/>• Indoor Positioning (BLE/QR/IMU)<br/>• Turn-by-Turn Navigation"]
    end

    subgraph Gateway["API & Communication Gateway"]
        APIGW["Reverse Proxy / Traefik / NGINX<br/>REST API (OpenAPI) • WebSocket (Realtime)"]
    end

    subgraph BackendServices["Core Platform (Go Modular Backend)"]
        AUTH["Identity & Access (RBAC / Multi-tenant)"]
        MAP["Map & Campus Service"]
        DT["Digital Twin Asset Service"]
        NAV["Navigation & Routing Engine (A*)"]
        SYNC["Offline Sync & Packaging Service"]
        IOT["IoT & Operational Telemetry (Phase 2)"]
    end

    subgraph DataPipeline["BIM & Spatial Data Pipeline (Python Worker)"]
        IFC["IFC 4.3 File (Upload)"]
        IFCOPEN["IfcOpenShell Worker Engine"]
        EXTRACT["Trích xuất Hierarchy & Topology"]
        GEN_TILES["Xuất 3D Tiles (Web)"]
        GEN_GLB["Xuất GLB / Addressables (Mobile)"]
        GEN_GRAPH["Sinh IndoorGML / Nav Graph"]
        
        IFC --> IFCOPEN
        IFCOPEN --> EXTRACT
        EXTRACT --> GEN_TILES
        EXTRACT --> GEN_GLB
        EXTRACT --> GEN_GRAPH
    end

    subgraph StorageLayer["Tầng Lưu Trữ & Cơ Sở Dữ Liệu"]
        PG["🐘 PostgreSQL 16 + PostGIS 3.4<br/>(Spatial data, Tenants, Hierarchy, Graph)"]
        S3["🪣 S3-Compatible Storage (MinIO / AWS S3)<br/>(IFC gốc, 3D Tiles, GLB, Offline Bundles)"]
        REDIS["⚡ Redis 7<br/>(Cache, Spatial Session, Realtime State)"]
        SQLITE["📁 SQLite (Client-side Mobile)<br/>(Offline Graph & Spatial R*Tree)"]
    end

    Clients --> Gateway
    Gateway --> BackendServices
    BackendServices --> StorageLayer
    DataPipeline --> S3
    DataPipeline --> PG
    SYNC --> SQLITE
```

---

## 📂 Cấu trúc thư mục Monorepo

```
.
├── apps/
│   ├── web/                     # Next.js 15, TypeScript, CesiumJS, TailwindCSS
│   └── mobile-unity/            # Unity 6 project, URP, Cesium for Unity, Addressables
│
├── services/
│   ├── core-api/                # Backend chính bằng Go (Clean Architecture / Modular)
│   │   ├── cmd/server/          # Entrypoint dịch vụ
│   │   ├── internal/            # Domain, Service, Repository, Handler
│   │   │   ├── auth/            # Multi-tenant Auth & RBAC
│   │   │   ├── campus/          # Quản lý Campus, Building, Floor, Room
│   │   │   ├── digitaltwin/     # Quản lý metadata BIM & Asset links
│   │   │   ├── navigation/      # A* Engine, đa tầng, accessible routing
│   │   │   └── sync/            # Đóng gói manifest & bundle cho offline
│   │   └── pkg/                 # Shared utilities, geo helpers
│   │
│   └── bim-worker/              # Xử lý BIM/IFC bằng Python + IfcOpenShell
│       ├── src/
│       │   ├── parsers/         # Đọc IFC 4.3, kiểm tra schema, toạ độ
│       │   ├── converters/      # IFC -> glTF/GLB, 3D Tiles
│       │   ├── graph_gen/       # Trích xuất IndoorGML 2.0 & Navigation Graph
│       │   └── worker.py        # Task queue consumer (Celery/NATS)
│       └── requirements.txt
│
├── shared/
│   ├── contracts/               # OpenAPI 3.1 specification, JSON Schemas
│   │   ├── openapi.yaml
│   │   ├── manifest-schema.json
│   │   └── indoorgml-subset.json
│   └── proto/                   # Protobuf definitions (nếu dùng gRPC/Sync format)
│
├── infra/
│   ├── docker/                  # Docker Compose môi trường dev hoàn chỉnh
│   │   ├── docker-compose.yml   # PostgreSQL + PostGIS, MinIO, Redis, Core-API
│   │   └── init-db/             # Roles RLS + 17-table PostGIS schema
│   └── k8s/                     # Helm charts & K8s manifests (Production target)
│
├── .env.example                 # Template biến môi trường chuẩn
├── Makefile                     # Build & orchestration tasks tiện ích
└── README.md                    # Tài liệu chính của dự án
```

---

## 🛠️ Ngăn xếp công nghệ (Technology Stack)

| Hạng mục | Công nghệ | Phiên bản khuyến nghị | Lý do lựa chọn |
| :--- | :--- | :--- | :--- |
| **Web Portal** | Next.js + React | v15 (App Router) | Tối ưu SEO cho cổng campus, SSR nhanh, quản trị dashboard mạnh |
| **Web 3D Engine** | CesiumJS | v1.120+ | Chuẩn OGC 3D Tiles streaming, xử lý tọa độ WGS84 toàn cầu, LOD tự động |
| **Mobile Core** | Unity (C#) | 2023 LTS / Unity 6 | Renderer 3D thời gian thực chuyên sâu, chạy đa nền tảng iOS & Android |
| **Mobile Geospatial**| Cesium for Unity | Latest stable | Native streaming 3D Tiles cho Android/iOS, tích hợp camera WGS84 |
| **Mobile Pipeline** | Unity URP | Universal Render Pipeline | Hiệu năng ổn định cho thiết bị di động tầm trung, tiết kiệm pin |
| **BIM Standard** | IFC 4.3 | ISO 16739-1:2024 | Chuẩn Open BIM mới nhất, hỗ trợ đầy đủ hạ tầng và kiến trúc chi tiết |
| **BIM Processing** | Python + IfcOpenShell | v0.7.0+ | Engine mã nguồn mở hàng đầu parse geometry, topology và thuộc tính IFC |
| **Indoor Standard** | IndoorGML 2.0 | OGC Standard | Chuẩn quốc tế mô hình hóa topology không gian và đồ thị chỉ đường trong nhà |
| **Backend Core** | Go | v1.23+ | Tốc độ vượt trội, bộ nhớ thấp, tính đồng thời cao cho API Gateway & Routing |
| **Primary Database**| PostgreSQL + PostGIS | PG 16 / PostGIS 3.4 | CSDL quan hệ chuẩn doanh nghiệp + hỗ trợ tính toán không gian 2D/3D hàng đầu |
| **Client Storage** | SQLite + R*Tree | v3.45+ | Nhúng trực tiếp trong Mobile, hỗ trợ tìm kiếm không gian offline tức thì |
| **Object Storage** | MinIO / AWS S3 | S3-Compatible API | Lưu trữ file IFC gốc, phân phối 3D Tiles và AssetBundles qua CDN |
| **Cache & State** | Redis | v7.2+ | Lưu session, cache navigation graph in-memory, publish sự kiện realtime |

---

## ⚡ Bắt đầu nhanh cho Nhà phát triển (Local Development)

### 1. Yêu cầu tiên quyết
- **Docker Desktop** (hỗ trợ Docker Compose v2)
- **Go** >= 1.23
- **Node.js** >= 20.x & `pnpm` hoặc `npm`
- **Python** >= 3.11 (phục vụ BIM Worker)
- **Unity Hub & Unity 2023.3 LTS / Unity 6** (nếu tham gia làm client Mobile)

### 2. Khởi động hạ tầng cơ sở (Docker Compose)
Khởi chạy PostgreSQL (PostGIS), MinIO (S3) và Redis:

```powershell
# Chạy toàn bộ hạ tầng backend cơ sở
docker compose -f infra/docker/docker-compose.yml up -d
```

Sau khi khởi chạy:
- **PostgreSQL / PostGIS:** `localhost:5432` (User: `postgres`, Pass: `postgres123`, DB: `digitaltwin`)
- **MinIO Console (S3):** `http://localhost:9001` (User: `minioadmin`, Pass: `minioadmin123`)
- **Redis:** `localhost:6379`

### 3. Khởi chạy Core Backend (Go API)
```powershell
cd services/core-api
go mod download
go run cmd/server/main.go
# API Server chạy tại http://localhost:8080 (Health check: http://localhost:8080/healthz)
```

### 4. Khởi chạy BIM Processing Worker (Python)
```powershell
cd services/bim-worker
python -m venv venv
.\venv\Scripts\Activate.ps1
pip install -r requirements.txt
python src/main.py
```

### 5. Khởi chạy Web Portal (Next.js + CesiumJS)
```powershell
cd apps/web
npm install
npm run dev
# Mở trình duyệt tại http://localhost:3000
```

---

## 📄 Bản quyền & Đóng góp
Dự án được phát triển theo hướng sản phẩm thương mại cho nền tảng Digital Twin & Dẫn đường trong nhà. Tham khảo hợp đồng API tại [shared/contracts/openapi.yaml](shared/contracts/openapi.yaml).

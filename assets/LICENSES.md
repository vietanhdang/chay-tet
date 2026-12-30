# Danh sách tài nguyên bên ngoài và giấy phép

Chỉ tải từ trang gốc của tác giả. Gói nào không ghi rõ giấy phép thì không dùng.

| Tệp | Nguồn | Tác giả | Giấy phép |
|---|---|---|---|
| assets/textures/asphalt_01_diff_1k.jpg | https://polyhaven.com/a/asphalt_01 | Poly Haven (Dario Barresi, Charlotte Baglioni) | CC0 |
| assets/textures/beige_wall_001_diff_1k.jpg | https://polyhaven.com/a/beige_wall_001 | Poly Haven | CC0 |
| assets/textures/concrete_floor_painted_diff_1k.jpg | https://polyhaven.com/a/concrete_floor_painted | Poly Haven | CC0 |
| assets/textures/nha_vai.jpg, nha_vai_n.jpg | https://polyhaven.com/a/rough_linen | Poly Haven | CC0 |
| assets/textures/nha_gach.jpg, nha_gach_n.jpg | https://polyhaven.com/a/large_floor_tiles_02 | Poly Haven | CC0 |
| assets/textures/nha_vua.jpg, nha_vua_n.jpg | https://polyhaven.com/a/painted_plaster_wall | Poly Haven | CC0 |
| assets/textures/nha_go.jpg, nha_go_n.jpg | https://polyhaven.com/a/wood_table_001 | Poly Haven | CC0 |
| assets/textures/may.png | tự sinh bằng code (mây) | dự án | - |
| assets/map/hanoi.json, ho_guom.json | https://www.openstreetmap.org (tải bằng `tools/osm_export.py`, `tools/map_real.py`) | © OpenStreetMap contributors | ODbL 1.0 |
| assets/fonts/BeVietnamPro-*.ttf | https://github.com/google/fonts/tree/main/ofl/bevietnampro | Be Vietnam Pro Project Authors | SIL OFL 1.1 (assets/fonts/OFL.txt) |

`assets/map/hanoi.json` ghi nền bản đồ Hà Nội thật: đường, sông hồ, ranh giới phường xã, vị trí các mốc có thật. Tệp này là dữ liệu phái sinh của OpenStreetMap nên cũng phải chia sẻ theo ODbL 1.0. Khi đưa vào game, phần credit phải ghi "© OpenStreetMap contributors".

Mặt tiền phố Hàng Đào trong `scripts/world/facades.gd` dựng lại theo ảnh 360 của bemaps trên Mapillary (https://www.mapillary.com, 9/2023, CC BY-SA 4.0); không chép ảnh vào game, tên cửa hàng đều đặt lại. Các ảnh trong `assets/map/anh_pho/` (do `tools/pho_anh.py` ghép, mã từng ảnh gốc nằm trong `assets/map/anh_pho.json`) là bản phái sinh của ảnh 360 do bemaps2_hn, bemaps_hn_kien và phoenix_mapping_front chụp năm 2023, đăng trên Mapillary (https://www.mapillary.com), CC BY-SA 4.0: đã cắt phẳng, ghép nối, cân màu và bỏ phần trời. Các tệp này giữ nguyên giấy phép CC BY-SA 4.0. Bản đồ trong game có dòng ghi nguồn; muốn phát hành thì phải thêm logo Mapillary kèm liên kết.

Mọi mô hình 3D khác (nhà ống, dây điện, biển hiệu, xe máy, người, đồ Tết) được dựng bằng code trong `scripts/world/`, do dự án tự làm.

Muốn thêm gói Kenney hoặc Quaternius: tự tải tay từ kenney.nl / quaternius.com, đặt vào `assets/third_party/<tên-gói>/`, ghi một dòng vào bảng trên.

## DejaVuSymbols.ttf
Bản cắt nhỏ (chỉ mũi tên, sao, ô đánh dấu) của DejaVu Sans. Giấy phép: Bitstream Vera Fonts License + phần đóng góp DejaVu thuộc phạm vi công cộng (https://dejavu-fonts.github.io/License.html). Dùng làm phông dự phòng cho các ký hiệu mà Be Vietnam Pro không có.

## Thư viện Rust (rust/)
- bytemuck 1.25.2: Zlib OR Apache-2.0 OR MIT
- cpal 0.17.3: Apache-2.0
- fontdue 0.9.5: MIT OR Apache-2.0 OR Zlib
- glam 0.30.10: MIT OR Apache-2.0
- indexmap 2.15.0: Apache-2.0 OR MIT
- miniquad 0.4.11: MIT OR Apache-2.0
- nanomp3 0.2.0: MIT OR Apache-2.0
- png 0.17.16: MIT OR Apache-2.0
- regex-lite 0.1.9: MIT OR Apache-2.0
- serde_json 1.0.157: MIT OR Apache-2.0
- zune-jpeg 0.5.17: MIT OR Apache-2.0 OR Zlib

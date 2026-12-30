# Chạy Tết

Trò chơi lái xe ôm và trò chuyện, bảy ngày cuối năm ở Hà Nội. Godot 4.8, renderer Compatibility (WebGL2), GDScript.
Dành cho người từ 18 tuổi. Mọi tên doanh nghiệp, ứng dụng, bệnh viện trong game đều là tên bịa.

## Chạy thử
- Mở thư mục bằng Godot 4.8 rồi bấm Chạy (F5).
- Bản web: `tools/build_web.sh`, rồi phục vụ thư mục `build/web` bằng một máy chủ tĩnh bất kỳ.
- Truyện: `content.gd` (khởi đầu), `content_week.gd` (cả tuần), `content_deep.gd` (mạch nối tiếp, mẹ Đạt, Sơn, Khoa, các kết riêng). `content_wild.gd` + `wild_director.gd` (thành phố phản ứng với người lái, gặp dọc đường, việc chở hàng), `content_more.gd` (năm khách truyện ngắn). `content_link.gd` (ba cuốc nối các khách với nhau, lượt chơi thứ hai, danh sách kết). Xem cảnh: `-- --deep-show=<thư mục>`; máy tự chơi đúng tốc độ người: `-- --autoweek=1 --human "--pick=câu;câu"`.
- Bản máy tính: Project → Export → Linux / Windows (đã có sẵn cấu hình trong `export_presets.cfg`).

## Điều khiển
| Việc | Bàn phím | Tay cầm |
|---|---|---|
| Ga / phanh | W / S | RT / LT |
| Lái | A / D hoặc ← → (ga, phanh: ↑ ↓) | Cần trái |
| Chọn câu trả lời | ↑ ↓, Space (hoặc chuột) | D-pad, A |
| Trò chuyện tự do | T | Y |
| Điện thoại (nhận cuốc, tin nhắn) | P | Back |
| Bản đồ lớn | M | |
| Sổ tay / ghi câu vừa nghe | J / N | X |
| Hỗ trợ giữ làn | G | |
| Đổi góc máy quay | C | |
| Tạm dừng | Esc | Start |
| Đánh dấu câu thoại lỗi | F9 | |
| Trong phòng trọ | WASD / mũi tên đi lại, E hoặc Space để làm (hoặc bấm vào nhãn) | |

### Buổi sáng ở phòng có tác dụng gì
- Ăn sáng: thêm sức (mì 5.000đ +14, chia cho Sơn 10.000đ, bánh chưng +20). Bỏ bữa thì mau mệt hơn. Sức dưới 30 bị khách chấm thấp, dưới 20 tay lái chao.
- Gọi Sơn dậy: Sơn đi làm đúng ca, đủ ba lần thì góp thêm 100.000đ tiền nhà. Bỏ mặc ba lần thì Sơn mất ca, mình phải bù. Cả hai đều vào đoạn kết.
- Nhắn tin hai chiều với mẹ, chủ trọ, Đạt, Sơn (bấm câu gợi ý hoặc tự gõ): `scripts/story/chats.gd`.

## Hội thoại với AI
Có ba chế độ, tự chọn khi chạy:
1. **artifact**: khi game chạy trong trang Claude, lời khách do Claude viết qua khả năng `sample` của trang (người chơi dùng hạn mức Claude của chính họ).
2. **proxy**: game gọi máy chủ trung gian trong `server/` (xem `server/README.md`). Địa chỉ máy chủ đặt ở `config/ai.cfg` (`proxy_url`) hoặc biến `window.CT_PROXY_URL` trong trang web.
3. **offline**: không có AI, khách trả lời bằng câu viết sẵn theo từ khóa.

**Khóa API không bao giờ nằm trong game hay trong kho này.** Chỉ máy chủ trung gian đọc nó từ biến môi trường.

## Cấu trúc
- `scripts/world`: bản đồ (đồ thị đường, hồ, sông, cầu, ngõ ẩn), dựng thành phố theo khối, giao thông, GPS, ngày đêm.
- `scripts/vehicle`: xe máy, máy quay.
- `scripts/story`: kịch bản (`content.gd`), tạo cuốc xe (`story.gd`), điều khiển một cuốc (`ride_director.gd`), bộ lọc nội dung.
- `scripts/ui`: HUD, bản đồ nhỏ, gương chiếu hậu, các màn hình.
- `data/cards.json`: thẻ nhân vật cho AI. `web/`: vỏ trang web và bộ dựng lời nhắc dùng chung.
- `assets/map/hanoi.json`: nền bản đồ Hà Nội thật lấy từ OpenStreetMap (đường, sông hồ, ranh giới phường xã, vị trí các mốc có thật), do `tools/osm_export.py` tạo. Đây là dữ liệu nguồn, không đóng gói vào game.
- `tools/osm_export.py`: `python -I tools/osm_export.py fetch` tải dữ liệu về `build/osm/raw`, `convert` đổi sang tệp của game, thêm `--preview build/osm/xem.png` để vẽ bản đồ xem trước.
- `assets/map/ho_guom.json`: khu Hồ Gươm đúng tỷ lệ 1:1 (1,4 × 2 km, từ chợ Đồng Xuân tới Nhà hát Lớn): phố và bề ngang phố, hình nền từng căn nhà, cây, bãi cỏ, lối đi. Tạo lại: `python -I tools/map_real.py fetch` rồi `python -I tools/map_real.py build --preview build/osm/ho_guom.png`. Số tầng, màu tường, biển hiệu phần lớn là đoán vì OpenStreetMap không có; chừng 1.570 căn mặt phố được xếp thêm ở chỗ chưa ai vẽ.
- Khu này dựng bằng `scripts/world/real_houses.gd` (nhà, cây, vườn), `real_marks.gd` (công trình nổi tiếng) và `shaders/ho.gdshader` (mặt hồ). `tools/map_area.py` là bản thu nhỏ 1:3 trước đó, chỉ còn để thử.
- Game mặc định chơi trên bản đồ thật này; bản đồ thu gọn cũ: `godot -- --old-map` (bản Rust vẫn dùng bản đồ cũ). Bản lưu từ bản đồ cũ mở được, xe về phòng trọ. Soát và cho xe tự chạy: `godot --headless --fixed-fps 60 -- --map-test`. Chụp ảnh: `godot -- --map-show=<thư mục>`. Đo độ mượt lúc xe chạy: `godot -- --ride-bench --gfx=2`. Đo độ nhạy tay lái và hình xe có đi đều không: `godot -- --ride-feel`.
- Sáu phố Hàng Đào, Hàng Ngang, Hàng Đường, Hàng Gai, Hàng Bạc, Hàng Mã dán ảnh chụp thật (ảnh 360 trên Mapillary) lên đúng từng căn nhà; các phố khác là nhà dựng 3D. `scripts/world/photo_front.gd` dán ảnh, ở xa dùng một ảnh gộp nhỏ, tới gần mới nạp ảnh nét. Ghép lại ảnh: đặt mã truy cập vào `build/osm/mapillary_token.txt`, chạy `python -I tools/pho_anh.py tai` rồi `cat` (`--xem <thư mục>` để soát từng dải), sau đó `godot --headless --import`. Muốn thêm phố thì thêm tên vào `STREETS`. Chạy lại `map_real.py` thì phải chạy lại `cat`. `pho_anh.py thu` tự kiểm tra phép cắt, không cần mạng. Không có thư mục ảnh thì cả sáu phố về nhà dựng 3D, riêng Hàng Đào có đoạn dựng tay theo ảnh (`facades.gd`). Vào thẳng Hàng Đào: `godot -- --hang-dao`.
- `server/`: máy chủ trung gian AI (Node).

## Tài sản
Xem `assets/LICENSES.md`. Hình khối đều dựng bằng code; kết cấu CC0 từ Poly Haven; phông Be Vietnam Pro (OFL).

## Kiểm tra tự động
- `godot --headless -- --check-story`: soát dữ liệu truyện (địa danh, cờ, điều kiện, chỗ trống).
- `godot --headless --fixed-fps 10 -- --autoweek=1 [keen]`: người chơi máy đi hết 7 ngày.
- `godot --headless --fixed-fps 60 -- --street-test --log`: thử chuyện ngoài đường (nhường người đi bộ, va chạm, còi, lấn làn, vỉa hè, tốc độ, cảnh sát, đèn đếm giây).
- `-- --stage-show=<thư mục>`: chụp mọi cảnh ngoài cuốc xe (phòng 204, quán ăn, bếp ở quê, giao thừa…). Cảnh dựng trong `scripts/world/stage.gd`, nhân vật nhìn gần trong `stage_actor.gd`.
- `-- --home-show=<thư mục> --part=1..5`: đi qua luồng phòng trọ, điện thoại, bữa ăn, gọi video, kết và chụp. Lời nằm trong `scripts/story/home_life.gd`, điều khiển ở `home_director.gd`.
- `-- --hang-show=<thư mục>`: chụp các cảnh đi chơi, ví, tin nhắn.
- `godot --headless --fixed-fps 60 -- --control-test`: sau khi đón khách, tông người, bị phạt, hết cuốc… phím WASD và mũi tên còn lái được không.
- `-- --autoweek=1 --resume`: như trên nhưng liên tục tắt máy rồi mở lại từ bản lưu.
- `godot --headless --fixed-fps 60 -- --curb-test`: xe leo vỉa hè, chĩa đầu vào tường, có người hoặc hàng xe chắn, có xuống lại đường được không.
- `godot --headless --fixed-fps 60 -- --wild-test`: thử tai tiếng khi tông xe, khóa tài khoản, việc chở hàng, gặp dọc đường, chạy tự do, hai kết riêng. Thêm `--wild` vào `--autoweek` để máy phá phách cả tuần; `-- --wild-show=<thư mục>` để chụp hình.
- `godot --headless -- --life-test`: thử nhắn tin, ăn sáng, gọi Sơn, tiền nhà.
- `-- --view-show=<thư mục> --part=0|1|2`: chụp phố ở nhiều khu, nhiều giờ, kèm thời gian dựng ô phố và số tam giác.
- `-- --street-show=<thư mục>`: chụp hình các loại xe, người và bảng va chạm. Lời thoại đường phố nằm trong `scripts/story/content_street.gd`.
- `godot --headless --fixed-fps 60 -- --drive-test`: đo cảm giác lái bằng phím mũi tên.

## Bảng cuốc xe
`scripts/story/ride_board.gd`: ba chỗ, cuốc nổ dần, có đếm ngược, để lâu thì tài xế khác nhận. Khách cốt truyện đặt trước nên không mất. Kiểm tra: `-- --board-test[=thư mục ảnh]`; đếm người trên phố: `--fixed-fps 10 -- --crowd-test`.

## Phố Tết
`scripts/world/tet_decor.gd` bày đào, quất, mai, cờ, phướn, dây cờ, cổng chào; dày dần theo ngày, chạy tự do thì đủ cả. Mẫu cây ở `tet_plants.gd`. Xem hình: `-- --view-show=<thư mục> --part=3 --market --tet-day=7` (`--kind=0..2`: phố, đường lớn, ngõ).

## Bản cài và mức đồ họa
`sh tools/build_desktop.sh` ra `build/ChayTet-Windows.zip` và `build/ChayTet-Ubuntu.tar.gz`. Bốn mức đồ họa ở `scripts/core/gfx.gd`: 0-2 dùng OpenGL, 3 dùng Forward+ (Vulkan). Thử một mức: `-- --gfx=0..3`, riêng mức 3 thêm `--rendering-method forward_plus` trước dấu `--`. So độ nặng các mức: `-- --bench --gfx=N`. Trong game: F3 xem số hình mỗi giây, F11 toàn màn hình.

## Giọng thu sẵn
`tools/make_voices.py` thu các câu viết sẵn bằng Gemini TTS vào `assets/voice/`. Khóa không nằm trong kho hay trong game. Câu chưa có tệp thì trên trang Claude dùng giọng Claude, nơi khác dùng giọng của máy.

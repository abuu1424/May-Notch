<p align="center"><img src="Sources/Branding/May.png" width="150" alt="Biểu tượng Mây"></p>

# Mây · 8.0 Beta 1

**Bản thử nghiệm dành cho Mac Apple Silicon.** Giao diện và khả năng tương thích có thể thay đổi. Đã thử trên MacBook Air M4. Ứng dụng được ký cục bộ, chưa được Apple công chứng.

Mây đưa nhạc, lời bài hát, phiên tập trung và lịch học lên vùng notch. Rê chuột để xem nhanh, bấm để mở rộng. Khi điều chỉnh âm lượng, rèm kính thu dần theo mức. Độ sáng thay đổi theo mặt trời.

## Dùng thử

1. Mở [bản thử nghiệm](https://github.com/abuu1424/May-Notch/releases/tag/v8.0.0-beta.1), tải gói dành cho Apple Silicon và kiểm tra SHA-256.
2. Thoát bản Mây cũ, giải nén và mở **Mây.app**. macOS có thể chặn bản ký cục bộ. Bạn có thể tự dựng từ mã nguồn phía dưới.
3. Bấm chuột phải lên notch để kết nối Chrome hoặc Spotify. Vào **Cài đặt Mây → Hiệu ứng** để xem thử.

Mây 8 dùng cùng mã ứng dụng với các bản cá nhân trước đó. Cài đặt có thể được dùng chung và macOS có thể yêu cầu cấp lại quyền sau cập nhật.

## Quyền và giới hạn

- Trợ năng phục vụ phím âm lượng, độ sáng và tính năng thông báo. Điều khiển độ sáng dùng giao diện riêng của macOS nên có thể ngừng hoạt động sau cập nhật hệ điều hành.
- Tự động hóa Chrome hoặc Spotify phục vụ điều khiển nhạc. Một số chức năng YouTube cần cho phép JavaScript từ Apple Events. Chỉ cấp cho ứng dụng bạn tin cậy.
- Âm thanh ứng dụng phục vụ sóng nhạc và căn lời cục bộ. Chrome có thể trộn nhiều tab. Lời có thể lệch, nhất là khi nhạc nền lớn hoặc điệp khúc lặp lại. Whisper có thể làm RAM tăng tạm thời.
- Khi tìm lời hoặc ảnh bìa, Mây gửi truy vấn bài hát tới dịch vụ bên ngoài. Không dùng micro để nhận giọng hát.
- Lịch, ghim văn bản và thông báo chuyển tiếp là các tính năng tùy chọn. Ghim chỉ những nội dung bạn muốn giữ trên máy.

## Dựng từ mã nguồn

Cần Mac Apple Silicon, Xcode có SDK macOS 26, CMake và kết nối mạng cho lần dựng đầu tiên. Mốc tối thiểu của ứng dụng là macOS 14. Tính năng nghe cần macOS 14.2 trở lên, còn nhận từng chữ bằng Apple Speech và kính gốc cần macOS 26.

```sh
bash Sources/build8.sh
bash Sources/check8.sh
open .build/v8/Mây.app
```

Bộ kiểm thử có mở giao diện thử nghiệm trên desktop. Thêm `--snapshot8` khi cần ảnh của riêng cửa sổ thử. Bản dựng tải whisper.cpp v1.7.6 và Whisper Base Q5_1, kiểm tra mã SHA-256 rồi đóng gói vào ứng dụng.

## Biểu tượng và tài liệu

- [Hướng dẫn tính năng](Guide.md)
- [Icon PNG 1024 px](Sources/Branding/May.png) · [Icon macOS](Sources/Branding/May.icns) · [Mã vẽ bằng Swift](Sources/Branding/MakeIcon.swift)
- [Giấy phép whisper.cpp](Sources/Branding/whisper.cpp-LICENSE.txt) và [Whisper](Sources/Branding/Whisper-LICENSE.txt)

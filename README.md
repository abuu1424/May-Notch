![Mây 8.0 Beta 1 trên nền Đại dương. Notch mở rộng hiển thị trình phát, câu hát hiện tại và đồng hồ tập trung.](docs/images/may.png)

<h1 align="center">Mây 8.0 · Beta 1</h1>
<p align="center"><strong>BẢN THỬ NGHIỆM</strong>　·　Apple Silicon　·　macOS 14 trở lên</p>
<p align="center">
  <a href="https://github.com/abuu1424/May-Notch/releases/download/v8.0.0-beta.1/May-8.0.0-beta.1-arm64.zip"><strong>↓ Tải Mây cho Mac (.zip)</strong></a>　·　
  <a href="#demo">Xem GIF</a>　·　
  <a href="#cai-dat">Cài đặt</a>　·　
  <a href="#cap-quyen">Cấp quyền</a>　·　
  <a href="#go-loi">Gỡ lỗi</a>　·　
  <a href="https://github.com/abuu1424/May-Notch/issues/new">Gửi góp ý</a>
</p>

Mây đưa trình phát nhạc, lời bài hát và đồng hồ tập trung lên vùng camera ở cạnh trên màn hình Mac. Rê chuột để xem nhanh, bấm để mở rộng hoặc **bấm chuột phải lên notch** để chọn nguồn nhạc và cài đặt.

> [!IMPORTANT]
> **Đây là bản dùng thử.** Mây được ký cục bộ và chưa được Apple công chứng. Phím hệ thống và thời điểm hiện lời có thể chưa chính xác trên mọi máy. Hãy đọc phần cài đặt trước khi mở ứng dụng và chỉ cấp quyền cho tính năng bạn muốn dùng.

<a id="cai-dat"></a>
## 01　Tải và cài đặt

1. **Kiểm tra máy.** Vào  → **Giới thiệu về máy Mac này**. Máy cần chip Apple dòng M và macOS 14 trở lên. Gói này không hỗ trợ Mac Intel. Thu âm thanh ứng dụng cần macOS 14.2 trở lên. Kính Liquid Glass gốc và tính năng nhận từng chữ bằng Apple Speech cần macOS 26.
2. **Tải đúng tệp.** Mở [trang Beta 1](https://github.com/abuu1424/May-Notch/releases/tag/v8.0.0-beta.1), tìm **Assets** và chọn **May-8.0.0-beta.1-arm64.zip** (khoảng 57 MB). Hai mục *Source code* dành cho người muốn tự biên dịch.
3. **Cài vào Ứng dụng.** Nếu đang dùng bản cũ, bấm chuột phải lên notch → **Thoát Mây**. Trong Finder → **Tải về**, bấm đúp tệp ZIP nếu trình duyệt chưa giải nén. Kéo **Mây.app** vào **Ứng dụng** (Applications).
4. **Mở Mây từ Ứng dụng.** Đưa chuột lên giữa cạnh trên màn hình. Mây chạy ở vùng notch nên bạn có thể không thấy biểu tượng trong Dock.

<details>
<summary><strong>Kiểm tra tệp ZIP trước khi mở</strong> · SHA-256</summary>

Nếu tệp còn trong thư mục Tải về với tên gốc, mở Terminal và chạy lệnh sau.

```sh
shasum -a 256 "$HOME/Downloads/May-8.0.0-beta.1-arm64.zip"
```

Đối chiếu chuỗi ở đầu kết quả với mã của **Beta 1** bên dưới. Nếu khác, dừng cài đặt và tải lại từ trang phát hành.

```text
20f3eeee5170e584c52685a3ea04fa2ebabec7eedd1cc7770edf47fc1977a1f1
```

</details>

### Nếu macOS không xác minh được nhà phát triển

Chỉ tiếp tục nếu bạn tin tưởng nguồn tải và đã kiểm tra tệp. Sau khi thử mở Mây một lần, vào ** → Cài đặt hệ thống → Quyền riêng tư & Bảo mật**. Tìm thông báo dành riêng cho Mây, chọn **Vẫn mở** (*Open Anyway*), xác thực nếu được hỏi rồi chọn **Mở**.

Nếu macOS báo ứng dụng chứa phần mềm độc hại, sẽ gây hại cho máy hoặc đã bị sửa đổi, **hãy dừng lại**. Giữ nguyên các biện pháp bảo vệ của macOS. [Đọc hướng dẫn mở ứng dụng an toàn của Apple](https://support.apple.com/vi-vn/102445).

<a id="demo"></a>
## 02　Thử Mây trong một phút

<table>
<tr>
<td align="center" width="58%"><strong>Mở và thu gọn notch</strong></td>
<td align="center" width="42%"><strong>Mướp trong giờ học</strong></td>
</tr>
<tr>
<td align="center"><img src="docs/images/notch.gif" width="340" alt="Notch mở rộng để hiện trình phát và ba dòng lời rồi thu về hai cánh nhỏ."></td>
<td align="center"><img src="docs/images/muop.gif" width="215" alt="Mướp đeo tai nghe, lim dim rồi nhảy lên khi đang đọc sách."></td>
</tr>
</table>

**Rèm âm lượng** · Tăng âm lượng để thu rèm, giảm để rèm khép lại.

![Rèm lụa thu sang phải rồi giãn về trái theo mức âm lượng.](docs/images/silk.gif)

**Độ sáng** · Mặt trời lên cao khi màn hình sáng hơn rồi hạ xuống khi trời tối dần.

![Mặt trời di chuyển và nền chuyển từ xanh đậm sang vàng khi tăng độ sáng rồi trở về mức ban đầu.](docs/images/sunrise.gif)

<details>
<summary>Xem ảnh tĩnh của hai thanh điều khiển và trang Học tập</summary>

![Notch thu gọn với rèm âm lượng 42% và mặt trời biểu thị độ sáng 85%.](docs/images/controls.png)

![Trang Học tập với Mướp, đồng hồ 25 phút và nút đặt mục tiêu.](docs/images/study.png)

</details>

**Thử hiệu ứng.** Bấm notch → **Cài đặt → Hiệu ứng và xem thử**. Chọn **Thử rèm**, **Thử nắng** hoặc **Thử Mướp** để xem chuyển động mà vẫn giữ nguyên âm lượng và độ sáng. Bạn có thể thử trước khi cấp Trợ năng.

**Nghe nhạc.** Phát một bài trên YouTube trong Chrome hoặc ứng dụng Spotify. Bấm chuột phải lên notch, chọn **YouTube · Chrome** hoặc **Spotify** rồi làm theo [hướng dẫn kết nối](#nhac). Bấm tên bài để hiện lời. Bật **Lời nhỏ cạnh notch** nếu muốn đọc khi thu gọn.

**Học cùng Mướp.** Chọn **Học tập → Bắt đầu phiên 25 phút**. Vào **Mục tiêu và phiên học** để đặt mục tiêu trong ngày. Cảnh vật thay đổi theo thời gian học.

**Chọn một góc trời.** Bấm chuột phải → **Cài đặt Mây…** để chọn Đại dương, Đêm sao, Cực quang, Thành phố mưa hoặc Đồi cỏ. Chọn **Theo giờ địa phương** để ánh sáng đổi trong ngày. Chọn một trong bốn bộ rồi bấm **Lưu bộ này** để dùng lại.

*Ảnh demo dùng giao diện Mây 8 với bài hát và lời mẫu. Xem thêm [Khay tạm, lịch học và tùy chỉnh hiệu ứng](Guide.md).*

<a id="cap-quyen"></a>
## 03　Cấp quyền theo tính năng

Bạn có thể bắt đầu với hẹn giờ và giao diện. Khi cần tính năng khác, mở ** → Cài đặt hệ thống → Quyền riêng tư & Bảo mật** (*System Settings → Privacy & Security*). Tên ứng dụng trong danh sách có thể là **Mây** hoặc **Mây Beta**.

| Bạn muốn dùng | Quyền cần xem | Phạm vi |
| --- | --- | --- |
| [Phím âm lượng và độ sáng](#phim) | Trợ năng | Nhận phím hệ thống |
| [Điều khiển nhạc](#nhac) | Tự động hóa | Chrome hoặc Spotify bạn đã chọn |
| [Sóng âm thật và căn giọng hát](#am-thanh) | Âm thanh hệ thống | Âm thanh của ứng dụng phát nhạc |
| [Đọc lịch và liên kết bài tập](#lich) | Lịch | Truy cập đầy đủ để đọc và cập nhật sự kiện |

<a id="phim"></a>
### Phím âm lượng và độ sáng

1. Bấm chuột phải lên notch. Nếu **Thay thanh âm lượng và độ sáng** đã có dấu ✓, chuyển tới bước 3. Nếu chưa, chọn mục này hoặc **Cấp Trợ năng cho âm lượng và độ sáng…**.
2. Trong **Quyền riêng tư & Bảo mật → Trợ năng** (*Accessibility*), bật Mây. Nếu chưa thấy, bấm **+**, chọn **Ứng dụng → Mây.app** và xác thực khi được hỏi.
3. Đợi vài giây. Kiểm tra **Thay thanh âm lượng và độ sáng** có dấu chọn. Bấm một phím âm lượng và một phím độ sáng trên MacBook. Rèm hoặc mặt trời sẽ xuất hiện ở cánh trái.

Trợ năng cho phép ứng dụng tương tác với giao diện hệ thống. Chỉ cấp nếu bạn tin tưởng Mây. **Thông báo iPhone qua Trợ năng** là tùy chọn thử nghiệm riêng, cần Mac đã nhận được thông báo chuyển tiếp có nhãn iPhone.

<a id="nhac"></a>
### YouTube trên Chrome và Spotify

1. Mở nguồn nhạc và phát một bài. Với Chrome, hãy thử một tab YouTube duy nhất trước.
2. Bấm chuột phải lên notch → chọn nguồn tương ứng. Khi macOS hỏi Mây có được điều khiển ứng dụng đó không, chọn **Cho phép** nếu đồng ý.
3. Nếu đã từ chối, vào **Quyền riêng tư & Bảo mật → Tự động hóa** (*Automation*), mở rộng mục **Mây** và bật **Google Chrome** hoặc **Spotify**. Nếu chưa có mục Mây, chọn lại nguồn trong menu notch để gửi yêu cầu.
4. **Riêng Chrome**, để Mây đọc thời gian video, vào thanh menu Chrome → **Xem → Nhà phát triển → Cho phép JavaScript từ Apple Events** (*View → Developer → Allow JavaScript from Apple Events*). Xác nhận và kiểm tra dấu ✓. Tùy chọn này cũng áp dụng cho ứng dụng khác có quyền tự động hóa Chrome. Bạn có thể bỏ qua nếu không muốn mở quyền này, nhưng lời có thể chỉ cuộn tay.
5. Mở notch, thử tạm dừng rồi phát tiếp. Kiểm tra tên bài và thời gian đang chạy khớp với trình phát.

<a id="am-thanh"></a>
### Sóng âm thật và tự căn lời

1. Bấm chuột phải → **Cài đặt Mây…** → bật **Tự căn theo giọng hát**. Muốn sóng phản ứng theo âm thanh, mở **Hiệu ứng…** và bật thêm **Sóng âm thật**.
2. Phát nhạc từ nguồn đã kết nối. Khi macOS hỏi, cho phép thu âm thanh ứng dụng nếu bạn đồng ý. Nếu đã từ chối, kiểm tra **Quyền riêng tư & Bảo mật → Ghi màn hình và âm thanh hệ thống** (*Screen & System Audio Recording*). Chọn mục **chỉ âm thanh hệ thống** nếu có. Tên mục thay đổi theo phiên bản macOS. [Xem hướng dẫn của Apple](https://support.apple.com/vi-vn/guide/mac-help/mchld6aa7d23/mac).
3. Nếu macOS yêu cầu, thoát và mở lại Mây. Tạm dừng các tab khác đang phát âm thanh rồi thử lại.

Mây xử lý âm thanh trên máy, không dùng micrô hay lưu bản ghi để căn lời. Khi tìm lời và ảnh bìa, Mây có thể gửi thông tin bài hát đến dịch vụ bên ngoài. Chrome có thể trộn âm thanh nhiều tab. Khi thiếu dữ liệu, sóng có thể là hiệu ứng minh họa và mốc lời chỉ là ước lượng.

<a id="lich"></a>
### Lịch và bài tập

Bấm chuột phải → **Lịch học và bài tập → Kết nối Lịch trên Mac…**. Chọn **Cho phép truy cập đầy đủ** nếu bạn muốn Mây đọc lịch và cập nhật sự kiện liên kết. Quyền này áp dụng cho lịch trên Mac, rộng hơn các bài tập bạn chọn. Kiểm tra lại ở **Quyền riêng tư & Bảo mật → Lịch**. Muốn dùng bài tập cục bộ, bạn có thể bỏ qua kết nối.

Để thu hồi quyền, tắt Mây trong mục tương ứng của macOS. Nếu đã bật JavaScript từ Apple Events, bạn có thể bỏ dấu chọn riêng trong Chrome.

<a id="go-loi"></a>
## 04　Khi có gì đó chưa đúng

| Hiện tượng | Cách xử lý |
| --- | --- |
| Vẫn hiện thanh mặc định của macOS | Thoát các bản Mây khác. Kiểm tra dấu chọn thay thanh và quyền Trợ năng. Sau cập nhật, nếu vẫn lỗi, xóa riêng mục Mây cũ bằng nút **−**, thêm lại bản trong **Ứng dụng** và mở lại. |
| Âm lượng được nhưng độ sáng không đổi | Thử màn hình tích hợp của MacBook. Màn hình ngoài có thể không hỗ trợ. Điều khiển độ sáng dùng giao diện riêng của macOS, có thể thay đổi sau cập nhật. |
| Lời trống, lệch hoặc hiện “Cuộn tay” | Kiểm tra thời gian video và quyền Chrome. Bật **Tự tìm lời từ nhiều nguồn**. Vào **Căn lời bài hát → Tìm lại lời** hoặc **Chọn tệp LRC…** nếu có tệp lời đúng phiên bản. |
| Máy dùng nhiều RAM khi nhận giọng | Whisper có thể dùng thêm bộ nhớ tạm thời. Thử tắt **Tự căn theo giọng hát** và **Sóng âm thật** nếu ưu tiên tiết kiệm pin. |
| Muốn gỡ bản thử nghiệm | Bấm chuột phải → **Thoát Mây**, thu hồi quyền rồi chuyển **Mây.app** trong Ứng dụng vào Thùng rác. Cài đặt cục bộ có thể còn lại. |

**[Báo lỗi trên GitHub](https://github.com/abuu1424/May-Notch/issues/new)** với phiên bản macOS, chip Mac, phiên bản Mây, các bước tái hiện và điều bạn mong đợi. Báo lỗi là công khai, hãy che tên tài khoản, lịch và nội dung thông báo trong ảnh.

---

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

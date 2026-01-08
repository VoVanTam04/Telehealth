# Nhật ký khám bệnh của Bác sĩ

## Tổng quan
Tính năng **Nhật ký khám bệnh** cho phép bác sĩ xem lại lịch sử tất cả các ca khám đã hoàn thành, được nhóm theo tháng/năm để dễ tìm kiếm và quản lý.

## Cấu trúc File

### `doctor_medical_journal_screen.dart`
**Mục đích**: Màn hình chính hiển thị nhật ký khám bệnh của bác sĩ.

**Chức năng chính**:
1. **Load dữ liệu** (`_loadAppointments`):
   - Lấy tất cả appointments của bác sĩ từ `AppointmentService().listMine()`
   - Lọc chỉ lấy các appointments có `status = 'COMPLETED'`
   - Sắp xếp theo thời gian giảm dần (mới nhất trước)

2. **Nhóm theo tháng** (`_groupByMonth`):
   - Nhóm appointments theo format "YYYY-MM" (ví dụ: "2025-11")
   - Tạo Map với key là tháng và value là danh sách appointments trong tháng đó

3. **Hiển thị UI**:
   - Loading state: Hiển thị CircularProgressIndicator khi đang tải
   - Error state: Hiển thị thông báo lỗi và nút "Thử lại"
   - Empty state: Hiển thị thông báo khi chưa có nhật ký
   - List view: Hiển thị danh sách nhóm theo tháng với pull-to-refresh

4. **Xử lý tap vào appointment** (`_handleAppointmentTap`):
   - Kiểm tra xem có hồ sơ khám bệnh tương ứng không
   - Nếu có: Hiển thị dialog cho phép chọn xem "Chi tiết lịch hẹn" hoặc "Hồ sơ khám bệnh"
   - Nếu không: Mở trực tiếp màn hình chi tiết lịch hẹn

5. **Dialog chọn xem** (`_showAppointmentOptionsDialog`):
   - Hiển thị dialog với 2 options:
     - "Chi tiết lịch hẹn": Mở `DoctorAppointmentDetailScreen`
     - "Hồ sơ khám bệnh": Mở `MedicalRecordDetailScreen`

**Widget con**:
- `_MonthSection`: Widget hiển thị một section cho một tháng
  - Header tháng với icon, tên tháng, và số lượng appointments
  - Danh sách appointments trong tháng
  
- `_JournalAppointmentCard`: Widget hiển thị một appointment trong nhật ký
  - Hiển thị ngày, giờ khám
  - Badge trạng thái thanh toán (ĐÃ TT / CHƯA TT)
  - Tap để xem chi tiết

## Tích hợp

### Navigation
Tính năng được tích hợp vào màn hình **Profile** của bác sĩ:
- File: `frontend/lib/features/doctor/profile/doctor_profile_screen.dart`
- Vị trí: Section "Nhật ký khám bệnh" (sau phần đánh giá, trước phần bảo mật)
- Cách truy cập: Vào tab "Hồ sơ" → Scroll xuống → Tap "Xem nhật ký khám bệnh"

### Dependencies
- `AppointmentService`: Lấy danh sách appointments
- `MedicalRecordService`: Kiểm tra và lấy hồ sơ khám bệnh
- `DoctorAppointmentDetailScreen`: Màn hình chi tiết lịch hẹn
- `MedicalRecordDetailScreen`: Màn hình chi tiết hồ sơ khám bệnh

## Luồng hoạt động

1. **Bác sĩ mở nhật ký**:
   - Vào Profile → Tap "Xem nhật ký khám bệnh"
   - Màn hình load và hiển thị loading indicator

2. **Load dữ liệu**:
   - Gọi API lấy tất cả appointments của bác sĩ
   - Lọc chỉ lấy appointments đã COMPLETED
   - Nhóm theo tháng/năm
   - Hiển thị danh sách

3. **Xem chi tiết**:
   - Tap vào một appointment
   - Nếu có hồ sơ: Hiển thị dialog chọn xem
   - Nếu không có: Mở trực tiếp chi tiết lịch hẹn

4. **Pull to refresh**:
   - Kéo xuống để reload dữ liệu mới nhất

## Lợi ích

1. **Theo dõi lịch sử**: Bác sĩ có thể xem lại tất cả các ca khám đã hoàn thành
2. **Tổ chức theo tháng**: Dễ tìm kiếm và quản lý theo thời gian
3. **Truy cập nhanh**: Có thể xem cả chi tiết lịch hẹn và hồ sơ khám bệnh
4. **Thống kê**: Dễ dàng đếm số ca khám trong từng tháng

## Cải tiến tương lai (nếu cần)

- [ ] Tìm kiếm theo tên bệnh nhân
- [ ] Filter theo khoảng thời gian
- [ ] Export nhật ký ra file PDF
- [ ] Thống kê số ca khám theo tháng
- [ ] Xem chi tiết hồ sơ trực tiếp từ card (không cần dialog)


# Magic V2Ray cho iOS đã Jailbreak (Root Daemon + WebUI)

Phiên bản biên dịch **Magic V2Ray** chạy dưới dạng **Root LaunchDaemon** kết hợp ứng dụng **MagicV2Ray.app (`WKWebView`)** cho iPhone/iPad đã Jailbreak (**Rootless** Dopamine / palera1n `iphoneos-arm64` và **Rootful** palera1n / unc0ver / Taurine `iphoneos-arm`).

## Tính năng hỗ trợ

- **Giao diện Magic V2Ray gốc 100%** (Tiếng Việt, quản lý danh mục, Smart Subscription Import, Auto-Reload, Routing Rules, GeoIP/GeoSite, DNS / Hijack DNS / Fake DNS `198.19.0.0/16`, Sniffing, RouteOnly, Fragment, Mux, TCPing, Check HTTP/IP, Traffic Stats).
- **Raw-socket Spoof SNI (`tlsspoof`)**:
  - Hỗ trợ đầy đủ **`wrong-sequence`**, **`wrong-checksum`**, **`wrong-ack`**, **`wrong-md5`**, **`low-ttl`** nhờ chạy quyền `root` ngoài sandbox với [raw_darwin.go](../core/xray-core/transport/internet/tls/tlsspoof/raw_darwin.go) đã được nâng cấp đọc `net.inet.tcp.pcblist_n` theo chuẩn TLV (`XSO_INPCB` / `XSO_TCPCB`, tương thích iOS 14–18+).
  - Tính năng **Tự động Spoof SNI** (`auto_spoof_sni`) tự động chuyển sang **`wrong-sequence`** (thay vì `decoy222` vốn chỉ dùng được trên Linux/Windows). Các cấu hình nhập từ Android có `spoofMethod=decoy222` cũng tự động được nâng cấp sang `wrong-sequence` / `low-ttl` khi khởi chạy.
- **`finalmask/rawpacket` đã vá cho Darwin/iOS**:
  - Vá lỗi byte-order `IP_HDRINCL` trên XNU (`ip_len`, `ip_off` theo host byte order) tại [spoof_rawsend.go](../core/xray-core/transport/internet/finalmask/rawpacket/spoof_rawsend.go).
  - Vá địa chỉ đích `sendto` trong [spoof_sender.go](../core/xray-core/transport/internet/finalmask/rawpacket/spoof_sender.go) dùng `dstIP` thật thay vì `srcIP` giả mạo.
  - Hỗ trợ chặn kernel TCP RST qua `pfctl` (nếu thiết bị có cài `pfctl` từ Procursus) tại [spoof_rst_darwin.go](../core/xray-core/transport/internet/finalmask/rawpacket/spoof_rst_darwin.go).
- **TUN hệ thống (`utun9`..`utun31`) hoạt động cả Wi-Fi (`en0`) lẫn 4G/5G (`pdp_ip0`)**:
  - Đã vá [tun_darwin.go](../core/xray-core/proxy/tun/tun_darwin.go) hỗ trợ route mặc định kiểu Point-to-Point không có cờ `RTF_GATEWAY` của mạng di động iOS (`pdp_ip0`).
  - Tự động gắn alias loopback `127.17.1.3` và `127.17.1.10..17` lên `lo0` để Check HTTP / Check IP / đo độ trễ hoạt động y hệt Android.

---

## Cách biên dịch ra file `.deb`

### Cách 1: Tự động bằng GitHub Actions (Không cần máy Mac)
1. Đẩy thư mục repo này lên GitHub cá nhân của bạn.
2. Vào tab **Actions** → chọn workflow **Build iOS Jailbreak (.deb)** → bấm **Run workflow**.
3. Sau khi chạy xong (~3–5 phút), tải artifact `magic-v2ray-ios-jb-debs` gồm cả 2 file:
   - `magic_v2ray_*_rootless_iphoneos-arm64.deb` (Dopamine / palera1n rootless, iOS 15–18)
   - `magic_v2ray_*_rootful_iphoneos-arm.deb` (palera1n rootful / unc0ver / Taurine, iOS 14–16)

### Cách 2: Biên dịch trực tiếp trên máy Mac
Yêu cầu: Xcode (có iPhoneOS SDK), Go (phiên bản khớp `core/xray-core/go.mod`), `ldid`, `dpkg`:

```bash
brew install ldid dpkg
git submodule update --init --depth 1 core/xray-core
./ios-jb/build.sh
```

File `.deb` sẽ xuất ra tại `ios-jb/dist/`.

---

## Cách cài đặt & sử dụng trên iPhone/iPad Jailbreak

1. Chuyển file `.deb` đúng loại jailbreak của máy (**Rootless** hoặc **Rootful**) sang iPhone rồi cài qua **Sileo / Zebra / Filza**, hoặc qua SSH:
   ```sh
   sudo dpkg -i magic_v2ray_*_rootless_iphoneos-arm64.deb
   ```
2. Sau khi cài, LaunchDaemon tự khởi động và biểu tượng **Magic V2Ray** xuất hiện trên màn hình chính.
3. Mở app **Magic V2Ray** (hoặc mở Safari tới đường dẫn in bởi lệnh `mv2-ios url`).
4. Quản lý nhanh qua SSH / NewTerm:
   ```sh
   mv2-ios status           # Xem trạng thái daemon, Xray-core và link WebUI
   sudo mv2-ios start       # Khởi động daemon
   sudo mv2-ios stop        # Dừng daemon và Xray-core
   sudo mv2-ios restart     # Khởi động lại daemon
   mv2-ios logs 100         # Xem 100 dòng log gần nhất
   sudo mv2-ios set-password admin  # Bật mật khẩu đăng nhập WebUI (tùy chọn)
   ```

Dữ liệu người dùng (profiles, cấu hình, geo assets) được lưu tại `/var/mobile/Library/MagicV2Ray` và được giữ lại khi nâng cấp hoặc gỡ cài đặt.

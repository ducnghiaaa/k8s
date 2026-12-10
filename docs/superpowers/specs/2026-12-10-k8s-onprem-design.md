# Thiết kế: cụm Kubernetes on-prem trên server cá nhân

Ngày 10/12/2026 · Trạng thái: **đã duyệt 10/12/2026**

## 1. Mục đích

Học và đi phỏng vấn bằng một cụm giống production nhất có thể, dùng nó để giải các bài toán doanh nghiệp chứ không chỉ chạy vài microservice.

**Đạt khi:**
- Mỗi bài toán ở mục 7 có kịch bản phá, cách sửa, số đo trước và sau, và một trang ghi lại để kể khi phỏng vấn.
- Dựng lại được cả cụm từ Git trên VM trắng.
- Giải thích được mỗi thành phần: vì sao chọn, thay bằng gì, hỏng thì sao.

**Không làm:**
- Chống được hỏng máy vật lý (chỉ có một máy).
- Multi-region, Ceph, service mesh.
- Mở cụm ra internet.

**Coi là thất bại nếu:** cài nhiều công cụ nhưng không công cụ nào từng được phá thử, hoặc copy lệnh mà không hiểu.

## 2. Ràng buộc

Đo trên máy Proxmox (`.190`) ngày 10/12:

| Thứ | Hiện trạng | Ảnh hưởng |
|---|---|---|
| CPU | i7-7700T, 4 nhân 8 luồng | Cấp khoảng 15 vCPU (overcommit 2 lần) |
| RAM | 1 thanh 16 GB DDR4-2667 SODIMM, **còn 1 khe trống**, tối đa 32 GB | **Dựng trên 16 GB trước**, mua thêm sau |
| NVMe 256G | Có bad sector | Nơi đặt etcd. **Chưa thay được**, xem cách giảm rủi ro ở mục 8 |
| SSD USB 500G | Chậm khi ghi nhiều | Không đặt etcd |
| Mạng | 1G, `192.168.1.0/24` | |
| Lab `k8s-lab` | VM 201–208 đang chạy | Bị thay thế |

## 3. Các phương án đã cân nhắc

| Phương án | Được | Mất | Kết quả |
|---|---|---|---|
| A. kubeadm | Tự làm certificate, etcd, upgrade, HA | Tốn công nhất | **Đã chọn** |
| B. RKE2 | Nhanh, hardening sẵn | Nhiều thứ bị ẩn | Đã có kinh nghiệm |
| C. Talos | Nhẹ, OS bất biến | Không SSH, ít học vận hành Linux | Loại |

## 4. Sơ đồ

```mermaid
flowchart TB
  U[Máy Mac: kubectl, trình duyệt]
  subgraph H["Proxmox .190 (đích, khi đủ 32 GB)"]
    subgraph C["Cụm kubeadm"]
      VIP((VIP API .230))
      CP["3 × control plane + etcd<br/>.231 .232 .233"]
      IN["2 × infra node<br/>.234 .235<br/>gateway, GitOps, giám sát"]
      WK["2 × worker<br/>.236 .237<br/>app, DB"]
      LB((MetalLB .240-.246))
    end
    UT["utility VM .238<br/>MinIO, Vault"]
  end
  U --> VIP --> CP
  U --> LB --> IN --> WK
  CP --- IN
  CP --- WK
  CP -. etcd snapshot .-> UT
  WK -. backup .-> UT
  classDef cp fill:#e8f0fe,stroke:#326ce5
  classDef ext fill:#f3f4f6,stroke:#6b7280
  class CP cp
  class UT,U ext
```

VIP API `.230` là IP ảo cho `kubectl` và kubelet (cổng 6443), do kube-vip giữ trên **một** control plane tại một thời điểm. Nó không phải đường vào của app: app đi qua IP của MetalLB.

### Giai đoạn 16 GB (hiện tại)

| VM | RAM | Đĩa | Đặt trên |
|---|---|---|---|
| `cp-01` | 3 GB | 25 GB | NVMe |
| `infra-01` | 3,5 GB | 60 GB | USB |
| `worker-01`, `worker-02` | 3 GB mỗi VM | 80 GB | USB |
| `utility-01` | 1 GB | 80 GB | USB |

Tổng 13,5 GB. `kubeadm init` vẫn đặt `controlPlaneEndpoint` là VIP, nên sau này thêm control plane mà không phải dựng lại. Khi cần tập HA thì bật chế độ diễn tập: 3 control plane 2,5 GB, 1 infra, 1 worker, tắt phần còn lại. Gateway 2 replica đặt trên infra và worker.

### Giai đoạn 32 GB (khi có thêm RAM)

| VM | Số | vCPU | RAM | Đĩa | Đặt trên |
|---|---|---|---|---|---|
| `cp-01..03` | 3 | 2 | 3 GB | 25 GB | NVMe |
| `infra-01..02` | 2 | 2 | 4 GB | 60 GB | USB |
| `worker-01..02` | 2 | 2 | 4,5 GB | 80 GB | USB |
| `utility-01` | 1 | 1 | 2 GB | 80 GB | USB |

Tổng 28 GB, chừa khoảng 3 GB cho Proxmox. Dải `.230` và `.240–.246` không trả lời ping ngày 10/12; **còn phải kiểm DHCP scope của router**.

Infra node có taint `node-role=infra:NoSchedule`. Chỉ thành phần nền tảng và DaemonSet được chạy ở đó.

## 5. Thành phần

| Lớp | Chọn | Lý do |
|---|---|---|
| Kubernetes | kubeadm **1.35**, sau đó nâng lên 1.36 | Cilium 1.20 hỗ trợ đến 1.36 (theo nguồn thứ cấp, kiểm lại khi cài) |
| API HA | kube-vip, etcd stacked | Phổ biến cho cụm on-prem |
| CNI | Cilium, thay kube-proxy | eBPF, có NetworkPolicy |
| LB + cổng vào | MetalLB L2 + Envoy Gateway, **2 replica**, anti-affinity, PDB | Cổng vào không phụ thuộc một pod |
| TLS | cert-manager với CA nội bộ, tên miền `*.k8s.home.arpa` | |
| Storage | Longhorn 2 replica trên worker; local-path cho PostgreSQL | DB tự nhân bản, tránh nhân bản hai lớp |
| DB | CloudNativePG, 1 primary + 1 replica | Có HA và failover để diễn tập |
| GitOps | Argo CD, app-of-apps, namespace `dev` và `prod` | |
| Secret | Vault trên `utility-01` + External Secrets Operator | Gần với cách doanh nghiệp quản lý secret |
| Chính sách | RBAC, ResourceQuota, NetworkPolicy mặc định chặn, Pod Security, Kyverno | |
| CI và image | GitHub Actions, GHCR, Trivy, cosign | Harbor để sau, tốn RAM |
| Giám sát | Prometheus, Grafana, Loki, Alertmanager | Đặt trong cụm trên infra node để học trọn phần này |
| Backup | etcd snapshot, Velero, CNPG WAL → MinIO | Cùng máy vật lý, nên chép thêm một bản về Mac |
| App chạy thử | **minibank** | Có tiền và giao dịch, hợp bài DB, audit, rollback |

## 6. Cách làm

**Tay trước, code sau:** mỗi lớp dựng tay một lần để hiểu, xoá đi, rồi dựng lại bằng code (Terraform cho VM, Ansible cho node và kubeadm, Argo CD cho phần trong cụm).

Mã nằm ở repo public `ducnghiaaa/k8s`. **Mọi lệnh, file, commit đều do chủ repo tự làm**; Claude chỉ hướng dẫn và kiểm (xem `CLAUDE.md`). Bí mật không vào Git.

| GĐ | Làm gì | Xong khi |
|---|---|---|
| 0 | Dọn lab cũ, đặt `windows10` `onboot=0` | Đo `fio` p99 fdatasync dưới 10 ms trên đĩa etcd |
| 1 | VM, kubeadm HA, Cilium | 4 node Ready; ở chế độ diễn tập, tắt 1 control plane thì `kubectl` vẫn chạy |
| 2 | MetalLB, Gateway, TLS, storage | HTTPS vào được; tắt node đang giữ IP, đường vào tự hồi phục |
| 3 | Argo CD, minibank, CNPG | Đẩy commit là deploy; failover DB không mất giao dịch đã commit |
| 4 | Giám sát, SLO, cảnh báo | Làm chậm app thì có cảnh báo |
| 5 | Bảo mật và chia tenant | Pod trái chính sách bị từ chối; team A không đọc được của team B |
| 6 | Chạy các bài ở mục 7 | Đủ 7 trang ghi chép |

## 7. Bài toán doanh nghiệp

| # | Bài toán | Kịch bản phá | Đo |
|---|---|---|---|
| 1 | Mất node, mất etcd | Tắt node; xoá dữ liệu etcd rồi khôi phục | RTO, RPO |
| 2 | Nâng cấp không gián đoạn | 1.35 → 1.36 khi đang bắn tải | Số request lỗi |
| 3 | Nhiều team chung cụm | Một team ăn hết tài nguyên, gọi lén service khác | Team khác có bị ảnh hưởng |
| 4 | Secret và chuỗi cung ứng | Đẩy image có CVE hoặc chưa ký | Có bị chặn |
| 5 | Phát hành và rollback | Đẩy bản lỗi lên prod | Thời gian rollback |
| 6 | Dữ liệu | Xoá nhầm bảng | Khôi phục về đúng phút (PITR) |
| 7 | Sự cố và SLO | Gây lỗi ngẫu nhiên, xử lý như trực ca | Thời gian phát hiện, postmortem |

## 8. Rủi ro

- **NVMe có bad sector, chưa thay:** vùng lỗi đã biết nằm trong đĩa của VM 104, nên **giữ nguyên đĩa đó, không xoá**, để vùng lỗi không được cấp lại cho VM khác. Theo dõi `smartctl`, snapshot etcd mỗi giờ sang `utility-01` và chép về Mac. Lỗi mới xuất hiện thì chuyển etcd sang USB và chấp nhận chậm.
- **etcd chậm** vì 3 member chung một đĩa: đo ở GĐ 0; không đạt thì xuống 1 control plane lúc bình thường, dựng 3 khi học HA.
- **Thiếu RAM** khi bật đủ stack: giới hạn thời gian giữ metric và log; tắt Loki trước tiên.
- **Một máy, một nguồn điện:** khi phỏng vấn nói rõ đây là HA ở mức node ảo.
- **Vault** phải unseal tay sau mỗi lần khởi động; khoá unseal cất ngoài máy `.190`.

## 9. Người triển khai tự quyết

Phiên bản patch của từng thành phần, cách chia chart và thư mục, ngưỡng cảnh báo, resource request.

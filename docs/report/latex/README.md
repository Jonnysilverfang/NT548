# Báo cáo NT548.R11 – CI/CD DevSecOps cho Microservices trên AWS

GVHD: Lê Anh Tuấn. Năm học 2026–2027.
- 24521068 – Nguyễn Ngọc Minh
- 24520885 – Nguyễn Trung Kiên
- 24521253 – Nguyễn Minh Nhật

## Mở trên Overleaf

Upload ZIP, chọn `main.tex` làm Main document và **XeLaTeX** làm compiler, sau đó nhấn Recompile.

Bộ nguồn dùng BibLaTeX với backend **BibTeX**. Các font Liberation được kèm trong `fonts/` để giữ bố cục khi biên dịch trên máy khác.

Biên dịch tại máy:

```bash
latexmk -xelatex main.tex
```

Hoặc:

```bash
xelatex main.tex
bibtex main
xelatex main.tex
xelatex main.tex
```

Tectonic cũng được hỗ trợ:

```bash
tectonic main.tex
```

## Tổ chức nội dung

- `misc/cover.tex`: thông tin bìa.
- `misc/abstract.tex`: tóm tắt.
- `chapters/chapter1.tex` đến `chapter5.tex`: năm chương chính.
- `chapters/observability.tex`: phần giám sát và log trong chương 3.
- `img/architecture.tex`: sơ đồ kiến trúc.
- `img/evidence/`: hình chụp triển khai.
- `references/references.bib`: tài liệu kỹ thuật tham khảo.

## Mẫu và font

Mẫu UIT: https://github.com/phuocan803/uit-course-report-template
Mẫu được sử dụng cho mục đích học thuật theo hướng dẫn tác giả. Xem `TEMPLATE-NOTICE.md` và `fonts/LICENSE.txt`.

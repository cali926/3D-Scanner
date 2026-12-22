# Vendored LibreDWG 0.14 (GPL-3.0)

In-app DWG export uses LibreDWG, the free DWG library by the Free
Software Foundation, licensed GPL-3.0-or-later (see COPYING).
Source: https://ftp.gnu.org/gnu/libredwg/libredwg-0.14.tar.gz
Vendored: src/ (27 C files + headers/specs), include/, jsmn/,
programs/my_stat.h. Only change: src/config.h hand-written for
iOS/Darwin (USE_WRITE on, HAVE_MACHINE_ENDIAN_H, iconv on).
Bridge: LidarRoomScan/DWGBridge.c (dxf_read_file -> dwg_write_file,
R2000). Personal sideload app, not App Store distributed; source
is in this repo per GPL.

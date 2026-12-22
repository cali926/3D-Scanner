// Bridge to vendored LibreDWG (GPL-3.0). Converts an ASCII DXF file
// to an R2000 DWG file. Returns 0 on success, LibreDWG error otherwise.
#ifndef DWGBridge_h
#define DWGBridge_h

int lidarscan_dxf_to_dwg(const char *dxf_path, const char *dwg_path);

#endif

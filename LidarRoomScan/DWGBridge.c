/* DXF -> DWG (R2000) via vendored LibreDWG, GPL-3.0.
   See Vendor/LibreDWG/COPYING and README-LIBREDWG.md. */
#include <string.h>
#include "dwg.h"
#include "DWGBridge.h"

int lidarscan_dxf_to_dwg(const char *dxf_path, const char *dwg_path) {
    Dwg_Data dwg;
    memset(&dwg, 0, sizeof(dwg));
    dwg.opts = 0;
    dwg.header.version = R_2000;
    int error = dxf_read_file(dxf_path, &dwg);
    if (error >= DWG_ERR_CRITICAL) {
        dwg_free(&dwg);
        return error;
    }
    dwg.header.version = R_2000;
    if (dwg.header.from_version == R_INVALID)
        dwg.header.from_version = R_2000;
    error = dwg_write_file(dwg_path, &dwg);
    dwg_free(&dwg);
    return error;
}

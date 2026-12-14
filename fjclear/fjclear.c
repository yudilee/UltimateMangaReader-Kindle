// fjclear: wipe the panel with a flashing GC16 pass.
//
// Called by the launcher right before the Amazon UI is handed the screen back, so the framebuffer
// never keeps showing a dead app's pixels (which look like a live dialog but swallow every tap),
// and right after the UI has been stopped, so the reader starts from a clean panel.
//
//   fjclear          full screen, flashing
//   fjclear -b       full screen, flashing, to black
//
// Built static against FBInk so nothing on the device has to match.
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#include "fbink.h"

int main(int argc, char *argv[])
{
    FBInkConfig cfg;
    memset(&cfg, 0, sizeof(cfg));
    cfg.is_quiet = true;
    cfg.wfm_mode = WFM_GC16;
    cfg.is_flashing = true;
    cfg.is_cleared = (argc > 1 && strcmp(argv[1], "-b") == 0);

    // The launcher's log is shared with the app, and this runs from its EXIT trap as well: the line
    // says when the panel was wiped and by which process.
    fprintf(stderr, "fjclear: pid %d clearing %sthe panel\n", (int)getpid(),
            cfg.is_cleared ? "to black, " : "");

    int fbfd = fbink_open();
    if (fbfd < 0) {
        fprintf(stderr, "fjclear: cannot open the framebuffer (%d)\n", fbfd);
        return 1;
    }

    int rc = fbink_init(fbfd, &cfg);
    if (rc < 0) {
        fprintf(stderr, "fjclear: fbink_init failed (%d)\n", rc);
        fbink_close(fbfd);
        return 1;
    }

    // A cleared pass paints the whole panel in the background colour; a plain refresh at 0,0 with
    // zero size means "the whole screen", which is what repaints whatever is really in the buffer.
    if (cfg.is_cleared)
        rc = fbink_cls(fbfd, &cfg, NULL, false);
    else
        rc = fbink_refresh(fbfd, 0, 0, 0, 0, &cfg);

    fbink_wait_for_complete(fbfd, LAST_MARKER);
    fbink_close(fbfd);
    fprintf(stderr, "fjclear: pid %d done (%d)\n", (int)getpid(), rc);
    return rc < 0 ? 1 : 0;
}

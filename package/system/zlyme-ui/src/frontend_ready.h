#ifndef ZLYME_FRONTEND_READY_H
#define ZLYME_FRONTEND_READY_H

// Publish /run/zlyme/frontend-ready after the first successful
// SDL_RenderPresent. The three lines are the software-readiness record.
// A failed present must not call this. The file is not a scanout claim.
bool zlyme_publish_software_ready(const char* path, const char* frontend);

#endif

/* GHC's prebuilt `unix` package refers to __xmknod, which glibc 2.33 dropped
   from its static library. Nothing in bot-tune calls it. */
#include <sys/stat.h>
int __xmknod(int ver, const char *path, mode_t mode, dev_t *dev) { (void)ver; return mknod(path, mode, *dev); }

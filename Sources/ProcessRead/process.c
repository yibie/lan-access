#include "ProcessRead.h"
#include <libproc.h>
#include <unistd.h>
int listIDs(int *ids, int bytes) { return proc_listallpids(ids,bytes); }
int readIdentity(int pid, char *path, int capacity, uint64_t *birth) {
    struct proc_bsdinfo a,b;
    if (proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&a,sizeof a)!=sizeof a ||
        a.pbi_uid!=getuid() || proc_pidpath(pid,path,capacity)<=0 ||
        proc_pidinfo(pid,PROC_PIDTBSDINFO,0,&b,sizeof b)!=sizeof b ||
        a.pbi_start_tvsec!=b.pbi_start_tvsec || a.pbi_start_tvusec!=b.pbi_start_tvusec) return -1;
    *birth=b.pbi_start_tvsec*1000000ULL+b.pbi_start_tvusec;
    return b.pbi_ppid;
}

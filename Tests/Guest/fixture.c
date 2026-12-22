#include <unistd.h>
#include <string.h>
int main(int argc,char **argv) {
 if(argc==1){
  if(fork()==0) execl("/tmp/Secret.app/Contents/Helpers/Daemon","Daemon","private-marker",NULL);
  sleep(6);
 } else {
  if(fork()==0) execl("/bin/sleep","sleep","18",NULL);
  sleep(18);
 }
 return 0;
}

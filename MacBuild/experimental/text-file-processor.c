/* SPDX-License-Identifier: Apache-2.0
 * C11 implementation of Soong text_file_processor's UTF-8 template operation.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct buffer { unsigned char *p; size_t n, cap; };
_Noreturn static void fail(const char *s) { fprintf(stderr, "text-file-processor: %s\n", s); exit(1); }
static void append(struct buffer *b, const void *p, size_t n) {
    if (n > SIZE_MAX - b->n - 1) fail("input too large");
    size_t need = b->n + n + 1;
    if (need > b->cap) {
        size_t cap = b->cap ? b->cap : 4096;
        while (cap < need) { if (cap > SIZE_MAX / 2) { cap = need; break; } cap *= 2; }
        void *q = realloc(b->p, cap); if (!q) fail("out of memory");
        b->p = q; b->cap = cap;
    }
    if (n) memcpy(b->p + b->n, p, n);
    b->n += n; b->p[b->n] = 0;
}
static size_t utf8(const unsigned char *s, size_t n, uint32_t *cp) {
    if (!n) fail("truncated UTF-8");
    unsigned c=s[0], k; uint32_t v;
    if (c < 0x80) { *cp=c; return 1; }
    if (c >= 0xc2 && c <= 0xdf) { k=2; v=c&31; }
    else if (c >= 0xe0 && c <= 0xef) { k=3; v=c&15; }
    else if (c >= 0xf0 && c <= 0xf4) { k=4; v=c&7; }
    else fail("invalid UTF-8");
    if (n < k) fail("truncated UTF-8");
    for (unsigned i=1;i<k;i++) { if ((s[i]&0xc0)!=0x80) fail("invalid UTF-8"); v=(v<<6)|(s[i]&63); }
    if ((k==3 && v<0x800) || (k==4 && v<0x10000) || (v>=0xd800 && v<=0xdfff) || v>0x10ffff) fail("invalid UTF-8");
    *cp=v; return k;
}
static int space(uint32_t c) {
    return (c>=9 && c<=13) || (c>=0x1c && c<=0x20) || c==0x85 || c==0xa0 || c==0x1680 ||
           (c>=0x2000 && c<=0x200a) || c==0x2028 || c==0x2029 || c==0x202f || c==0x205f || c==0x3000;
}
static struct buffer read_text(const char *path) {
    FILE *f=fopen(path,"rb"); if (!f) { perror(path); exit(1); }
    struct buffer raw={0}, result={0}; unsigned char tmp[8192]; size_t n;
    while ((n=fread(tmp,1,sizeof tmp,f))) append(&raw,tmp,n);
    if (ferror(f) || fclose(f)) fail("input read failed");
    for (size_t i=0;i<raw.n;) {
        uint32_t cp; size_t len=utf8(raw.p+i,raw.n-i,&cp);
        if (cp=='\r') { append(&result,"\n",1); i+=len; if (i<raw.n && raw.p[i]=='\n') i++; }
        else { append(&result,raw.p+i,len); i+=len; }
    }
    free(raw.p); return result;
}
static int allowed(unsigned char c) {
    return (c>='a'&&c<='z') || (c>='A'&&c<='Z') || (c>='0'&&c<='9') || c==' ' || c=='_' || c=='/' || c=='.' || c=='-';
}
int main(int argc, char **argv) {
    if (argc!=3) { fprintf(stderr,"usage: %s INPUT OUTPUT\n",argv[0]); return 2; }
    struct buffer in=read_text(argv[1]), out={0};
    const char prefix[]="{CONTENTS_OF:"; const size_t plen=sizeof prefix-1;
    size_t i=0, last=0;
    while (i<in.n) {
        if (in.n-i<plen || memcmp(in.p+i,prefix,plen)) { i++; continue; }
        size_t start=i+plen, end=start;
        while (end<in.n && allowed(in.p[end])) end++;
        if (end==start || end>=in.n || in.p[end]!='}') { i++; continue; }
        append(&out,in.p+last,i-last);
        size_t pathlen=end-start; char *path=malloc(pathlen+1); if (!path) fail("out of memory");
        memcpy(path,in.p+start,pathlen); path[pathlen]=0;
        struct buffer value=read_text(path); free(path);
        size_t a=0, last_nonspace=0, pos=0; int seen=0;
        while (pos<value.n) { uint32_t cp; size_t len=utf8(value.p+pos,value.n-pos,&cp); if (!seen && space(cp)) a=pos+len; else { seen=1; if (!space(cp)) last_nonspace=pos+len; } pos+=len; }
        if (seen) append(&out,value.p+a,last_nonspace-a);
        free(value.p); i=end+1; last=i;
    }
    if (in.n>last) append(&out,in.p+last,in.n-last);
    FILE *f=fopen(argv[2],"wb"); if (!f) { perror(argv[2]); return 1; }
    if (out.n && fwrite(out.p,1,out.n,f)!=out.n) fail("output write failed");
    if (fclose(f)) fail("output close failed");
    free(in.p); free(out.p); return 0;
}

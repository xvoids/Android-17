#include <openssl/evp.h>
#include <openssl/x509.h>
#include <stdio.h>
#include "pin.h"
int main(void){
 const unsigned char *p=pin;
 EVP_PKEY *k=d2i_PUBKEY(NULL,&p,sizeof(pin));
 EVP_MD_CTX *ctx=EVP_MD_CTX_new();
 unsigned char sig[256],buf[65536];
 FILE *s=fopen("pending.sig","rb"),*f=fopen("pending.zip","rb");
 if(!k||!ctx||!s||!f||fread(sig,1,256,s)!=256||fgetc(s)!=EOF||ferror(s)||
 EVP_DigestVerifyInit(ctx,NULL,EVP_sha256(),NULL,k)!=1)return 1;
 size_t n,len=0;
 while((n=fread(buf,1,sizeof(buf),f))){
 len+=n;
 if(len>33554432||EVP_DigestVerifyUpdate(ctx,buf,n)!=1)return 1;
 }
 return ferror(f)||len<28||EVP_DigestVerifyFinal(ctx,sig,256)!=1;
}

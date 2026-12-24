// Single bounded job. No file/URL audio input, no transcript on disk.
#include "whisper.h"
#include <unistd.h>
#include <cstdio>
#include <cstring>
#include <vector>
#include <string>
#include <cmath>
#include <algorithm>
int main(int argc,char **argv) {
    if(argc!=3 || (strcmp(argv[2],"vi") && strcmp(argv[2],"en")))return 1;
    alarm(16);
    std::vector<float> audio(16000*10);
    size_t n=fread(audio.data(),sizeof(float),audio.size(),stdin);
    if(n<16000*6)return 2;
    float peak=0;
    for(size_t i=0;i<n;i++) peak=std::max(peak,std::abs(audio[i]));
    if(peak<0.003f)return 3;
    for(size_t i=0;i<n;i++)audio[i]*=0.9f/peak;
    auto cp=whisper_context_default_params();
    cp.use_gpu=false;
    auto ctx=whisper_init_from_file_with_params(argv[1],cp);
    if(!ctx)return 4;
    auto p=whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    p.language=argv[2];p.n_threads=3;p.greedy.best_of=1;
    p.no_context=true;p.token_timestamps=true;p.temperature_inc=0;
    p.print_progress=p.print_realtime=p.print_timestamps=p.print_special=false;
    p.suppress_nst=true;
    if(whisper_full(ctx,p,audio.data(),int(n)))return 5;
    for(int i=0;i<whisper_full_n_segments(ctx);i++){
        std::string word;
        int64_t t=-1;
        float prob=0;
        int count=0;
        auto flush=[&]{
            if(!word.empty() && word.size()<64 && t>=0 && t*160<n && prob>0.28f*count)
                printf("%lld %s\n",(long long)t,word.c_str());
            word.clear();t=-1;prob=0;count=0;
        };
        for(int j=0;j<whisper_full_n_tokens(ctx,i);j++){
            auto d=whisper_full_get_token_data(ctx,i,j);
            if(d.id>=whisper_token_eot(ctx))continue;
            auto s=whisper_full_get_token_text(ctx,i,j);
            if(*s==' ') {flush();while(*s==' ')s++;}
            if(!*s)continue;
            if(t<0)t=d.t0;
            word+=s;prob+=d.p;count++;
        }
        flush();
    }
    whisper_free(ctx);
}

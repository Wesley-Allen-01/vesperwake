// Offline 360-degree painting pass. Output is packed sRGB + a visibility mask for the stars.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <thread>
#include <vector>
using namespace std;
constexpr float pi=3.14159265359f;
struct V {
    float x,y,z;
    V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};}
    V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
    V operator*(float k)const{return {x*k,y*k,z*k};}
    V operator*(V b)const{return {x*b.x,y*b.y,z*b.z};}
};
float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float len(V a){return sqrtf(dot(a,a));}
V unit(V a){return a*(1/len(a));}
V cross(V a,V b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
float sat(float a){return clamp(a,0.f,1.f);}
float mix(float a,float b,float t){return a+(b-a)*t;}
V mix(V a,V b,float t){return a+(b-a)*t;}
float sm(float a,float b,float x){x=sat((x-a)/(b-a));return x*x*(3-2*x);}
float g(float x){return expf(-x*x);}
float sq(float x){return x*x;}
float pw(float a,float p){return powf(max(a,0.f),p);}
uint32_t hash32(uint32_t h){h^=h>>16;h*=0x7feb352d;h^=h>>15;h*=0x846ca68b;return h^(h>>16);}
float lattice[128*128*128];
inline float n3(V p){
    int x=floorf(p.x),y=floorf(p.y),z=floorf(p.z);
    float u=p.x-x,v=p.y-y,w=p.z-z;
    u=u*u*(3-2*u);v=v*v*(3-2*v);w=w*w*(3-2*w);
    int a=x&127,b=(x+1)&127,c=(y&127)<<7,d=((y+1)&127)<<7,e=(z&127)<<14,f=((z+1)&127)<<14;
    return mix(mix(mix(lattice[a+c+e],lattice[b+c+e],u),mix(lattice[a+d+e],lattice[b+d+e],u),v),
        mix(mix(lattice[a+c+f],lattice[b+c+f],u),mix(lattice[a+d+f],lattice[b+d+f],u),v),w);
}
V twist(V p){return {0.8f*p.y+0.6f*p.z,-0.8f*p.x+0.36f*p.y-0.48f*p.z,-0.6f*p.x-0.48f*p.y+0.64f*p.z};}
float fb(V p,int count,float decay=.53f){
    float amp=.64f,v=0;
    for(int i=0;i<count;i++){v+=amp*n3(p);p=twist(p)*2.078f+V{.71f,1.8f,2.93f};amp*=decay;}
    return v;
}
const V star=unit({-.20f,.085f,-1}),C=unit({.60f,.31f,-1}),axisX=unit(cross(C,{0,1,0})),up=cross(axisX,C);
const float R=.321f;
const V ringN=unit(up+axisX*.295f-C*.176f),light=unit(axisX*(-1)+up*.46f-C*.185f);
const V moon=unit({-.387f,.244f,-1});
float belts(float r) {
    float taper=sm(1.115f,1.36f,r)*sm(2.09f,1.933f,r);
    float lanes=.24f*sm(1.07f,1.39f,r)+.59f*sm(1.34f,1.44f,r)*sm(1.715f,1.67f,r)
        +.38f*sm(1.746f,1.76f,r)*sm(1.958f,1.92f,r)+.35f*g((r-2.021f)*290)+.42f*g((r-1.303f)*230);
    float waves=.76f+.09f*sinf(228*r)+.04f*sinf(632*r)+.035f*sinf(977*r);
    return sat((lanes*waves*(1-.82f*g((r-1.568f)*117))+.045f)*taper+.09f*g((r-2.154f)*322));
}
V background(V d,float& mask){
    float sd=len(d-star);
    float longi=atan2f(d.x,-d.z),lat=asinf(d.y);
    V p={d.x*3.2f,d.y*4.2f,d.z*3.37f};
    float bend=fb(p*.84f,5),wave=fb(p+V{31,8,6},5);
    float ribbon=d.y-.426f*d.x+.053f*d.z+.052f*sinf(4*d.z+.8f)+.05f*sinf(5*d.x)+.145f*bend;
    float ribbon2=d.y+.565f*d.x-.055f*d.z+.225f*wave;
    V color=V{3.6f,5.3f,12.f}+V{3,5,10}*(.45f+.72f*bend)+V{6,5,9}*(.5f+.83f*wave);
    float main=g(ribbon*3.4f),band=g(ribbon*8),band2=g(ribbon2*5.4f);
    float nearstar=g(sd*3.7f),lobe=g(len(d-unit({.15f,.24f,-1}))*2.17f);
    float other=g(len(d-unit({-.64f,-.12f,.86f}))*1.9f);
    float back=g(len(d-unit({1,.04f,.22f}))*1.67f);
    float density=main+band2*.3f+lobe*.6f+other*.57f+back*.5f;
    if(density>.012f){
        V q=p+V{bend*.55f,wave*.51f,bend*.3f-wave*.27f};
        q=q+V{fb(q*1.67f,5),fb(q*1.67f+V{17,0,6},5),wave}*.19f;
        V T={q.x*2.4f,q.y*5.2f-q.x*2.20f,q.z*2.46f};
        float clouds=fb(T,8,.59f),veils=fb(T*2.23f+V{0,7,18},7,.62f);
        float sharp=fb(T*4.12f+V{.8f,3.7f,0},6,.61f);
        float streaks=g((ribbon+.064f*wave-.052f*clouds)*19);
        float shell=sm(-.11f,.14f,clouds+veils*.32f)*(.79f+.49f*sharp);
        float filigree=g((clouds+veils*.38f+.07f)*13.f);
        float opacity=sat(.46f+.92f*clouds+.23f*sharp);
        float core=main*(.16f+.38f*shell+.34f*opacity)+band*.27f+streaks*.19f;
        float tip=sat(.2f+.72f*wave+veils*.42f);
        V blue=mix({34,40,82},{22,112,131},sat(.29f+1.2f*wave+.6f*other));
        V violet=mix({92,49,159},{177,84,155},sat(.35f+clouds*.9f+wave*.48f));
        V palette=mix(blue,violet,sat(.78f+.84f*bend-.37f*d.x-.61f*other));
        palette=mix(palette,{251,173,115},sat(nearstar*1.3f+.5f*other));
        float veil=(.54f+.54f*lobe+.45f*other+.45f*back+.16f*nearstar);
        color=color+palette*(core*(.47f+.51f*opacity+.2f*veils)*veil)
            +V{65,112,147}*(band2*(.08f+.35f*opacity+.16f*veils)*(.14f+lobe*.32f+back+other))
            +V{111,93,161}*(lobe*(.11f+.27f*opacity+.12f*clouds))
            +V{45,88,103}*(back*(.13f+.30f*shell+.25f*tip));
        float dark=sm(.055f,-.145f,veils+clouds*.34f+.075f*sharp);
        float cut=g((ribbon+.023f+wave*.055f+clouds*.04f)*14.2f);
        color=color*(1-sat((.27f*main+.58f*cut+.18f*lobe)*dark)*.91f);
        color=color+V{137,84,175}*(filigree*(.038f+.059f*tip)*density*shell);
        color=color+V{127,97,81}*(nearstar*(.17f+.23f*sharp+.27f*streaks)*(.35f+.61f*shell));
        V grit=twist(p)*35+q*3;
        float dust=fb(grit,5,.69f);
        float wisp=fb(grit*.17f,6,.62f);
        color=color*(1+.25f*dust*sat(density)+.23f*wisp*sat(density));
        color=color+V{113,78,147}*(density*(.051f+.13f*dust+.1f*wisp));
        color=color+V{35,106,138}*(.84f*band2*sm(.06f,1.f,d.x)*(.42f+.33f*dust+.23f*wisp));
        mask=.5f+sat(.32f+core*.62f+opacity*.17f)*.5f;
    }
    color=color+V{140,85,44}*(.28f*g(sd*4)+.64f*g(sd*12)+1.13f*g(sd*34));
    V axis=unit(cross(star,{0,1,0})); float horizontal=dot(d,axis),vertical=dot(d,cross(axis,star));
    color=color+V{209,140,75}*(g(sd*5)*g(vertical*580)*.5f+g(sd*9)*g(vertical*124)*.26f);
    float peak=max({color.x,color.y,color.z});
    if(peak>132)color=color*((132+95*(1-expf((132-peak)/95)))/peak);
    return color;
}
V world(V d,float& mask){
    V c=background(d,mask);
    float dd=dot(d,C), b=sqrtf(max(0.f,1-dd*dd))/R;
    V delta=d*dd-C;
    if(dd>0 && b<1.38f){
        float side=sat(.42f+.76f*dot(delta*(1/R),light));
        if(b>1){
            float h=b-1;
            c=c+V{66,181,243}*((.21f+.83f*side)*(expf(-h*15)*.5f+expf(-h*68)*.76f))
                +V{245,232,190}*(side*expf(-h*145));
        }else{
            mask=0;
            V n=(delta-d*(R*sqrtf(1-b*b)))*(1.f/R);
            float mu=sat(-dot(n,d)),ndl=dot(n,light);
            V q={dot(n,axisX),dot(n,up),dot(n,C)};
            q={q.x+.18f*q.y,q.y-.18f*q.x,q.z};
            V w=q*4;
            float elev=fb(w,8,.61f),shore=fb(w*3.12f+V{3,4,7},6,.58f);
            float shelf=g((elev+.11f*shore-.14f)*8);
            V ocean=mix({8,54,88},{12,163,169},sat(.54f+elev*1.58f+.35f*shore));
            ocean=ocean+V{15,60,47}*(shelf*(.68f+.38f*shore));
            V land=mix({35,99,100},{163,161,95},sat(.3f+elev*.69f+shore*.67f));
            V terrain=mix(ocean,land,sm(.206f,.24f,elev+shore*.11f));
            float swirl=fb(w*.95f+V{6,7,2},5);
            float sx=q.x+.27f,sy=q.y-.14f;
            float dist=sqrtf(sx*sx+sy*sy);
            float omega=5.5f*expf(-dist*dist*28);
            q.x=sx*cosf(omega)-sy*sinf(omega)-.27f;
            q.y=sx*sinf(omega)+sy*cosf(omega)+.14f;
            V weather={q.x*5.f+1.3f*sinf(8*q.y+1.1f*swirl)+swirl,q.y*13.f+swirl*1.4f+elev*.47f,q.z*5.f+elev*1.3f};
            weather=weather+V{fb(weather,4),fb(weather+V{11,1,3},5),swirl}*.59f;
            float humidity=fb(weather,7,.59f)+.19f*shore+.16f*swirl;
            float cirrus=fb(weather*2.6f+V{0,8,0},6,.65f);
            float cloud=sat(.84f*sm(.013f,.42f,humidity)+.43f*sm(.12f,.43f,cirrus+.25f*humidity));
            cloud=sat(cloud+(.57f+.34f*sinf(atan2f(q.y-.14f,q.x+.27f)*3+dist*45))*expf(-dist*dist*57))*sm(.006f,.025f,dist);
            terrain=mix(terrain,{217,239,240},cloud);
            float glow=sat(ndl*1.18f+.11f);
            float tr=-dot(n,ringN)/dot(light,ringN);
            float shadow=tr>0?belts(len(n+light*tr)):0;
            float illum=pw(glow,.66f)*(1-shadow*.69f);
            V dark=V{4,11,23}+terrain*V{.028f,.067f,.112f};
            c=mix(dark,terrain,illum);
            c=c+V{14,69,102}*(pw(1-mu,2)*(.19f+.86f*side))+
                V{60,175,202}*(pw(1-mu,5)*(.27f+.79f*side))+
                V{255,239,193}*(pw(1-mu,15)*side);
            c=c+V{253,174,111}*(pw(sat(dot(n,unit(light-d))),57)*(.88f-.78f*cloud));
        }
    }
    float t=dot(C,ringN)/dot(d,ringN);
    if(t>0 && t<2.0f){
        V v=(d*t-C)*(1.f/R);
        float r=len(v);
        if(r<2.2f&&r>1.09f&&(b>1||t<dd)){
            float opacity=belts(r);
            float shadow=dot(v,light)<0?sm(.94f,1.02f,len(cross(v,light))):1;
            float forward=g(len(star-d)*2.5f);
            V tint=mix({117,146,171},{233,213,188},sat(.6f+.4f*sinf(r*19)+.48f*forward));
            V ring=tint*(.27f+.72f*shadow)+V{85,47,24}*forward;
            c=mix(c,ring,opacity);
            mask*=1-opacity;
        }
    }
    float md=dot(d,moon),dist=sqrtf(max(0.f,1-md*md))/.041f;
    if(md>0&&dist<1.25f){
        if(dist<1){
            V normal=(d*md-moon-d*(.041f*sqrtf(1-dist*dist)))*(1/.041f);
            float mu=sat(-dot(normal,d)),nl=dot(normal,unit(star-moon+moon*.22f));
            float height=fb(normal*7,5);
            c=V{8,9,17}+V{25,31,48}*((.38f+height*.27f)*pw(sat(-normal.x+.4f),.8f))+
                V{226,180,151}*(pw(sat(nl),.58f)*(.92f+.43f*height))+
                V{108,89,93}*(pw(1-mu,8)*.68f);
            mask=0;
        }else c=c+V{101,77,74}*(.16f*expf(-(dist-1)*17));
    }
    return c;
}
int main(int argc,char**argv){
    for(int i=0;i<128*128*128;i++)lattice[i]=hash32(i)*4.65661287e-10f-1;
    int width=atoi(argv[1]),preview=atoi(argv[2]),height=preview?width*9/16:width/2;
    vector<unsigned char> pixel(4*width*height);
    atomic<int> row{0};
    auto render=[&]{
        while(true){
            int y=row++;if(y>=height)break;
            for(int x=0;x<width;x++){
                float u=(x+.5f)/width-.5f,v=.5f-(y+.5f)/height;
                V d=preview?unit({u*2.15f,v*1.21f,-1}):V{sinf(u*2*pi)*cosf(v*pi),sinf(v*pi),-cosf(u*2*pi)*cosf(v*pi)};
                float mask=1;V rgb=world(d,mask);
                if(preview)rgb=rgb+V{254,194,135}*(.38f*g(len(d-star)*35)+1.13f*g(len(d-star)*106));
                int idx=4*(y*width+x);
                pixel[idx]=clamp(rgb.x+.5f,0.f,255.f);pixel[idx+1]=clamp(rgb.y+.5f,0.f,255.f);pixel[idx+2]=clamp(rgb.z+.5f,0.f,255.f);pixel[idx+3]=sat(mask)*255;
            }
        }
    };
    thread workers[6]; for(auto&t:workers)t=thread(render);for(auto&t:workers)t.join();
    fwrite(pixel.data(),1,pixel.size(),stdout);
}

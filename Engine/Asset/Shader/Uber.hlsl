

#define NUM_POINT_LIGHT 8
#define NUM_SPOT_LIGHT 8

struct FAmbientLightInfo
{
    float4 Color; //x,y,z = r,g,b , w = intensity
};
struct FDirectionalLightInfo
{
    float4 Color;
    float3 Direction;
};
struct FPointLightInfo
{
    float4 Color;
    float3 Position;
    float Radius;
    float DistanceFalloffExponent;
    float AttenuationDistanceRadius;
    float2 Padding;
};
struct FSpotLightInfo
{
    float4 Color;
    float3 Position;
    float Radius;
    float3 Direction;
    float AngleIn;
    float AngleOut;
    float DistanceFalloffExponent;
    float AttenuationDistanceRadius;
    float AngleFalloffExponent;
    float AttenuationAngleRad;
    float3 Padding;
};
cbuffer constants : register(b0)
{
    row_major float4x4 World;
    row_major float4x4 NormalWorld;
};

cbuffer PerFrame : register(b1)
{
    row_major float4x4 View; // View Matrix Calculation of MVP Matrix
    row_major float4x4 Projection; // Projection Matrix Calculation of MVP Matrix
    float3 CamPos;
    float Near;
    float Far;
};
cbuffer MaterialConstants : register(b2)
{
    float4 Ka; // Ambient color
    float4 Kd; // Diffuse color
    float4 Ks; // Specular color
    float Ns; // Specular exponent
    float Ni; // Index of refraction
    float D; // Dissolve factor
    uint MaterialFlags; // Which textures are available (bitfield)
    float Time;
};
cbuffer Lighting : register(b3)
{
    FAmbientLightInfo AmbientLight;
    FDirectionalLightInfo DirectionalLight;
    FPointLightInfo PointLights[NUM_POINT_LIGHT];
    FSpotLightInfo SpotLights[NUM_SPOT_LIGHT];
};

Texture2D DiffuseTexture : register(t0); // map_Kd
Texture2D AmbientTexture : register(t1); // map_Ka
Texture2D SpecularTexture : register(t2); // map_Ks
Texture2D NormalTexture : register(t3); // map_Ns
Texture2D AlphaTexture : register(t4); // map_d
Texture2D BumpTexture : register(t5); // map_bump

SamplerState SamplerWrap : register(s0);

// Material flags
#define HAS_DIFFUSE_MAP	 (1 << 0)
#define HAS_AMBIENT_MAP	 (1 << 1)
#define HAS_SPECULAR_MAP (1 << 2)
#define HAS_NORMAL_MAP	 (1 << 3)
#define HAS_ALPHA_MAP	 (1 << 4)
#define HAS_BUMP_MAP	 (1 << 5)


struct VS_INPUT
{
    float3 position : POSITION;
    float3 normal : NORMAL;
    float4 color : COLOR;
    float2 tex : TEXCOORD0;
};

struct PS_INPUT
{
    float4 SVPos : SV_POSITION; // Transformed position to pass to the pixel shader
    float3 WorldNormal : NORMAL;
    float2 tex : TEXCOORD1;
    float3 WorldPos : TEXCOORD2;

};
struct PS_OUTPUT
{
    float4 SceneColor : SV_Target0;
    float4 NormalData : SV_Target1;
};



float3 CalculateAmbientLight(FAmbientLightInfo LightInfo)
{
    return LightInfo.Color.rgb * LightInfo.Color.w;
}
float3 CalculateDirectionLight(FDirectionalLightInfo LightInfo)
{
    return LightInfo.Color.rgb * LightInfo.Color.w;
}
float3 CalculatePointLight(FPointLightInfo LightInfo, float3 WorldPos)
{
    float Dis = length(LightInfo.Position - WorldPos);
    float Att = 1 - pow(saturate(Dis / LightInfo.Radius), LightInfo.AttenuationDistanceRadius);
    return LightInfo.Color.rgb * LightInfo.Color.w * Att;
}
float3 CalculateSpotLight(FSpotLightInfo LightInfo, float3 WorldPos, float3 Normal)
{
    float WorldToLight = LightInfo.Position - WorldPos;
    float L = normalize(WorldToLight);
    float Dis = length(WorldToLight);
    float DisAtt = 1 - pow(saturate(Dis / LightInfo.Radius), LightInfo.AttenuationDistanceRadius);
    float CosIn = cos(LightInfo.AngleIn);
    float CosOut = cos(LightInfo.AngleOut);
    float CosCur = dot(LightInfo.Direction, -L);
    float AngleAtt = 1 - pow(saturate((CosCur - CosOut) / (CosIn - CosOut)), LightInfo.AttenuationAngleRad);
    return LightInfo.Color.rgb * LightInfo.Color.w * DisAtt * AngleAtt;
}


float3 CalculateAmbient(float3 LightColor)
{
    float3 Ambient = CalculateAmbientLight(AmbientLight);
    return Ambient;
}
float3 CalculateLambertDiffuse(float3 LightColor, float3 L, float3 Normal)
{
    float NdotL = saturate(dot(Normal, L));
    return LightColor * NdotL;
}
float3 CalculateBlinnPhongSpecular(float3 LightColor, float3 L, float3 Normal, float3 View, float Shiniess)
{
    float3 H = normalize(L + View);
    float NdotH = saturate(dot(Normal, H));
    float SpecularValue = pow(NdotH, Shiniess);
    return LightColor * SpecularValue;
}

//float3 Gouroud(float3 WorldPos, float3 Normal, float3 View, float Shiniess)
//{
//    //Ambient + Diffuse + Specular in vs
//    float3 Ambient = CalculateAmbient(CalculateAmbientLight(AmbientLight));
//    float3 Diffuse = float3(0, 0, 0);
//    float3 Specular = float3(0, 0, 0);
    
//    float3 DirectionalLightColor = CalculateDirectionLight(DirectionalLight);
//    Diffuse += CalculateLambertDiffuse(DirectionalLightColor, -DirectionalLight.Direction, Normal);
//    Specular += CalculateBlinnPhongSpecular(DirectionalLightColor, -DirectionalLight.Direction, Normal, View, Shiniess);
    
//    for (int i = 0; i < NUM_POINT_LIGHT;i++)
//    {
//        float3 PointLightColor = CalculatePointLight(PointLights[i], WorldPos);
//        float3 L = normalize(PointLights[i].Position - WorldPos);
//        Diffuse += CalculateLambertDiffuse(PointLightColor, L, Normal);
//        Specular += CalculateBlinnPhongSpecular(PointLightColor, L, Normal, View, Shiniess);
//    }
    
//    for (int i = 0; i < NUM_SPOT_LIGHT;i++)
//    {
//        float3 SpotLightColor = CalculateSpotLight(SpotLights[i], WorldPos, Normal);
//        float3 L = normalize(SpotLights[i].Position - WorldPos);
//        Diffuse += CalculateLambertDiffuse(SpotLightColor, L, Normal);
//        Specular += CalculateBlinnPhongSpecular(SpotLightColor, L, Normal, View, Shiniess);
//    }
//    return Ambient + Diffuse + Specular;
//}
//float3 Lambert(float3 WorldPos, float3 Normal)
//{
//     //Ambient + Diffuse + Specular in vs
//    float3 Ambient = CalculateAmbient(CalculateAmbientLight(AmbientLight));
//    float3 Diffuse = float3(0, 0, 0);
    
//    float3 DirectionalLightColor = CalculateDirectionLight(DirectionalLight);
//    Diffuse += CalculateLambertDiffuse(DirectionalLightColor, -DirectionalLight.Direction, Normal);
    
//    for (int i = 0; i < NUM_POINT_LIGHT; i++)
//    {
//        float3 PointLightColor = CalculatePointLight(PointLights[i], WorldPos);
//        float3 L = normalize(PointLights[i].Position - WorldPos);
//        Diffuse += CalculateLambertDiffuse(PointLightColor, L, Normal);
//    }
    
//    for (int i = 0; i < NUM_SPOT_LIGHT; i++)
//    {
//        float3 SpotLightColor = CalculateSpotLight(SpotLights[i], WorldPos, Normal);
//        float3 L = normalize(SpotLights[i].Position - WorldPos);
//        Diffuse += CalculateLambertDiffuse(SpotLightColor, L, Normal);
//    }
//    return Ambient + Diffuse;
//}
//float3 BlinnPhong(float3 WorldPos, float3 Normal, float3 View, float Shiniess)
//{
//     //Ambient + Diffuse + Specular in vs
//    float3 Ambient = CalculateAmbient(CalculateAmbientLight(AmbientLight));
//    float3 Diffuse = float3(0, 0, 0);
//    float3 Specular = float3(0, 0, 0);
    
//    float3 DirectionalLightColor = CalculateDirectionLight(DirectionalLight);
//    Diffuse += CalculateLambertDiffuse(DirectionalLightColor, -DirectionalLight.Direction, Normal);
//    Specular += CalculateBlinnPhongSpecular(DirectionalLightColor, -DirectionalLight.Direction, Normal, View, Shiniess);
    
//    for (int i = 0; i < NUM_POINT_LIGHT; i++)
//    {
//        float3 PointLightColor = CalculatePointLight(PointLights[i], WorldPos);
//        float3 L = normalize(PointLights[i].Position - WorldPos);
//        Diffuse += CalculateLambertDiffuse(PointLightColor, L, Normal);
//        Specular += CalculateBlinnPhongSpecular(PointLightColor, L, Normal, View, Shiniess);
//    }
    
//    for (int i = 0; i < NUM_SPOT_LIGHT; i++)
//    {
//        float3 SpotLightColor = CalculateSpotLight(SpotLights[i], WorldPos, Normal);
//        float3 L = normalize(SpotLights[i].Position - WorldPos);
//        Diffuse += CalculateLambertDiffuse(SpotLightColor, L, Normal);
//        Specular += CalculateBlinnPhongSpecular(SpotLightColor, L, Normal, View, Shiniess);
//    }
//    return Ambient + Diffuse + Specular;
//}

//각 쉐이딩에서 사용하는 빛의 개념에 대한 컬러값을 받아오는 함수
//각 쉐이딩 기법에 대한 컬러값을 받아오는 함수
PS_INPUT mainVS(VS_INPUT i)
{
    PS_INPUT o;
    float3 WorldPos = mul(float4(i.position, 1), World);
    float3 WorldNormal = mul(float4(i.normal, 1), NormalWorld);
    float3 ViewPos = mul(float4(WorldPos, 1), View);
    o.SVPos = mul(float4(ViewPos, 1), Projection);
    o.tex = i.tex;
    o.WorldNormal = WorldNormal;
    o.WorldPos = WorldPos;
    return o;
}

PS_OUTPUT mainPS(PS_INPUT i)
{
    float3 DiffuseColor = Kd;
    float3 SpecularColor = Ks;
    float3 AmbientColor = Ka;
    float3 WorldNormal = normalize(i.WorldNormal);
    float3 WorldPos = i.WorldPos;
    float3 View = normalize(CamPos - WorldPos);
    
    if (MaterialFlags & HAS_DIFFUSE_MAP)
    {
        DiffuseColor = DiffuseTexture.Sample(SamplerWrap, i.tex);
    }
    if (MaterialFlags & HAS_AMBIENT_MAP)
    {
        AmbientColor = AmbientTexture.Sample(SamplerWrap, i.tex);
    }
    if (MaterialFlags & HAS_SPECULAR_MAP)
    {
        SpecularColor = SpecularTexture.Sample(SamplerWrap, i.tex);
    }
    if (MaterialFlags & HAS_NORMAL_MAP)
    {
        //TBN 처리 필요
    }
    
    float3 Ambient = CalculateAmbient(CalculateAmbientLight(AmbientLight));
    float3 Diffuse = float3(0, 0, 0);
    float3 Specular = float3(0, 0, 0);
    
    float3 DirectionalLightColor = CalculateDirectionLight(DirectionalLight);
    Diffuse += CalculateLambertDiffuse(DirectionalLightColor, -DirectionalLight.Direction, WorldNormal);
    Specular += CalculateBlinnPhongSpecular(DirectionalLightColor, -DirectionalLight.Direction, WorldNormal, View, Ns);
    
    for (int i = 0; i < NUM_POINT_LIGHT; i++)
    {
        float3 PointLightColor = CalculatePointLight(PointLights[i], WorldPos);
        float3 L = normalize(PointLights[i].Position - WorldPos);
        Diffuse += CalculateLambertDiffuse(PointLightColor, L, WorldNormal);
        Specular += CalculateBlinnPhongSpecular(PointLightColor, L, WorldNormal, View, Ns);
    }
    
    for (int i = 0; i < NUM_SPOT_LIGHT; i++)
    {
        float3 SpotLightColor = CalculateSpotLight(SpotLights[i], WorldPos, WorldNormal);
        float3 L = normalize(SpotLights[i].Position - WorldPos);
        Diffuse += CalculateLambertDiffuse(SpotLightColor, L, WorldNormal);
        Specular += CalculateBlinnPhongSpecular(SpotLightColor, L, WorldNormal, View, Ns);
    }
    PS_OUTPUT o;
    o.SceneColor = float4(Ambient * AmbientColor + Diffuse * DiffuseColor + Specular * SpecularColor, 1);
    o.NormalData = float4(WorldNormal, 1);
    return o;
}
   

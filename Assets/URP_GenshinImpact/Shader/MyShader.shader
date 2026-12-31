Shader "Unlit/Ramp"
{
    Properties
    {
        [NoScaleOffset][MainTexture] _Diffuse ("Diffuse", 2D) = "white" {}
        [NoScaleOffset]_NormalMap ("Normal", 2D) = "white"{}
        [NoScaleOffset]_LightMap ("Light Map", 2D) = "white"{}
        
        [Space(30.0)]
        [NoScaleOffset]_ShadowRamp( "Shadow_Ramp" , 2d) = "white"{}
        _bright( "亮面范围" , float) = 0.99
        _grey( "灰面范围" , float) = 1.14
        _dark( "暗面范围" , float) = 0.5
        
        [Space(30.0)]
        [NoScaleOffset]_MetalMap( "MetalMap" , 2d) = "white"{}
        _gloss( "高光范围" , Range(1, 256.0)) = 1
        _glossStrength( "高光强度" , Range(0.0, 1.0)) = 1
        _metalMapColor( "金属反射颜色" , color) = (1.0, 1.0, 1.0, 1.0)
    }

    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" "Queue" = "Geometry" }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            
        

        TEXTURE2D(_Diffuse);
        SAMPLER(sampler_Diffuse);
        TEXTURE2D(_NormalMap);
        SAMPLER(sampler_NormalMap);
        TEXTURE2D(_LightMap);
        SAMPLER(sampler_LightMap);
        TEXTURE2D(_ShadowRamp);
        SAMPLER(sampler_ShadowRamp);
        TEXTURE2D(_MetalMap);
        SAMPLER(sampler_MetalMap);
        CBUFFER_START(UnityPerMaterial)
            float _bright;
            float _grey;
            float _dark;
            float _gloss;
            float _glossStrength;
            float3 _metalMapColor;  //金属折射颜色
        CBUFFER_END
        
        float3 Metal(float3 nDirVS, float4 lightmap, float3 baseColor)
        {
            float metalMask = step(0.9, lightmap.r);  //金属遮罩
            //采样metalMap
            float3 metalMap = SAMPLE_TEXTURE2D(_MetalMap, sampler_MetalMap, nDirVS.rg * 0.5 + 0.5).r;
            metalMap = lerp(_metalMapColor, baseColor, metalMap);  //金属反射颜色
            metalMap = lerp(0.0, metalMap, metalMask);  //遮罩非金属区域
            return metalMap;  //输出结果 
        }
        
        float3 Spec(float NdotL, float NdotH, float4 lightmap, float3 baseColor)
        {
            float blinnPhong = pow(max(0.0, NdotH), _gloss);  //Blinn-Phong
            float3 specular = blinnPhong * lightmap.r * _glossStrength;  //高光强度
            specular = specular * lightmap.b;  //混合高光细节
            specular = baseColor * specular;  //叠加固有色
            lightmap.g = smoothstep(0.2, 0.3, lightmap.g);  //lightmap.g
            float halfLambert = smoothstep(0.0, _grey, NdotL + _dark) * lightmap.g;  //半Lambert
            float brightMask = step(_bright, halfLambert);  //亮面
            specular = specular * brightMask;  //遮罩暗面
            return specular;  //输出结果
        }
        
        float3 ShadowRamp(float4 lightMap, float NdotL)
        {
            float ao = smoothstep(0.2, 0.3, lightMap.g);
            float halfLambert = smoothstep(0.0, 0.5, NdotL) * ao;
            float brightMask = step(_bright, halfLambert);

            float rampV = lightMap.a * 0.4 + 0.55;
            float2 rampUV = float2(halfLambert, rampV);
            float3 ramp = SAMPLE_TEXTURE2D(_ShadowRamp, sampler_ShadowRamp, rampUV).rgb;
            float3 diffuseLight = lerp(ramp, halfLambert.xxx, brightMask);  
            
            return diffuseLight;
        }
        
        float4 body(float NdotL, float NdotH, float NdotV,float4 baseColor, float4 lightMap, float3 normalVS)
        {
            float3 ramp = ShadowRamp(lightMap, NdotL);
            float3 diffuse = baseColor.rgb * ramp;
            float3 specular = Spec(NdotL, NdotH, lightMap, baseColor);  //高光
            float3 metal = Metal(normalVS, lightMap,baseColor);
            
            diffuse = diffuse * step(lightMap.r, 0.9);  //遮罩金属区域
            return float4(diffuse + specular + metal, 1);
        }
        

        ENDHLSL
        
        Pass
        {
            Name "Unlit"
            Tags { "LightMode" = "head" }
            Cull Back

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS : NORMAL;
                float2 uv : TEXCOORD0;
                float4 tangent : TANGENT;  //获取顶点切线

            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                
                //矩阵
                float4 TtoW0 : TEXCOORD1;  //x切线,y副切线,z法线,w顶点
                float4 TtoW1 : TEXCOORD2;  //x切线,y副切线,z法线,w顶点
                float4 TtoW2 : TEXCOORD3;  //x切线,y副切线,z法线,w顶点
            };

            Varyings vert(Attributes input)
            {
                Varyings output;
                output.positionCS = TransformObjectToHClip(input.positionOS.xyz);
                output.uv = input.uv;
                
                float3 nDirWS = TransformObjectToWorldNormal(input.normalOS);  //世界空间法线
                float3 tDirWS = TransformObjectToWorld(input.tangent.xyz);  //世界空间切线
                float3 bDirWS = cross(nDirWS, tDirWS) * input.tangent.w;  //世界空间副切线
                float3 posWS = TransformObjectToWorld(input.positionOS.xyz);  //世界顶点位置
                //构建矩阵
                output.TtoW0 = float4(tDirWS.x, bDirWS.x, nDirWS.x, posWS.x);  //x切线,y副切线,z法线,w顶点
                output.TtoW1 = float4(tDirWS.y, bDirWS.y, nDirWS.y, posWS.y);  //x切线,y副切线,z法线,w顶点
                output.TtoW2 = float4(tDirWS.z, bDirWS.z, nDirWS.z, posWS.z);  //x切线,y副切线,z法线,w顶点
                return output;
            }

            half4 frag(Varyings input) : SV_Target
            {
                float4 baseColor = SAMPLE_TEXTURE2D(_Diffuse, sampler_Diffuse, input.uv);
                float4 lightMap = SAMPLE_TEXTURE2D(_LightMap, sampler_LightMap, input.uv);

                Light light = GetMainLight();
                float3 nDirTS = UnpackNormal(SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, input.uv)).rgb;  //切线空间法线(采样法线贴图并解码)
                float3 normalWS = normalize(half3(dot(input.TtoW0.xyz, nDirTS), dot(input.TtoW1.xyz, nDirTS), dot(input.TtoW2.xyz, nDirTS)));
                float3 posWS = float3(input.TtoW0.w, input.TtoW1.w, input.TtoW2.w);  //世界空间顶点
                float3 lightWS= normalize(light.direction);  //世界光源方向(平行光)
                float3 viewWS = normalize(_WorldSpaceCameraPos.xyz - posWS.xyz);  //世界观察方向
                float3 halfWS = normalize(viewWS + lightWS) ;  //半角方向
                float3 normalVS = normalize(mul((float3x3)UNITY_MATRIX_V, normalWS));  //世界空间法线转观察空间法线
                
                float NdotL = dot(normalWS, lightWS);
                float NdotH = dot(normalWS, halfWS);  //Blinn-Phong
                float NdotV = dot(normalWS, viewWS);  //菲涅尔
                float4 color = body(NdotL, NdotH, NdotV, baseColor, lightMap, normalVS);
                
                return color;
            }
            ENDHLSL
        }

        Pass
        {
            Name "Unlit"
            Tags { "LightMode" = "back" }
            Cull Front

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            
            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS : NORMAL;
                float2 uv : TEXCOORD1;
                float4 tangent : TANGENT;  //获取顶点切线

            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                
                //矩阵
                float4 TtoW0 : TEXCOORD1;  //x切线,y副切线,z法线,w顶点
                float4 TtoW1 : TEXCOORD2;  //x切线,y副切线,z法线,w顶点
                float4 TtoW2 : TEXCOORD3;  //x切线,y副切线,z法线,w顶点
            };

            Varyings vert(Attributes input)
            {
                Varyings output;
                output.positionCS = TransformObjectToHClip(input.positionOS.xyz);
                output.uv = input.uv;
                
                float3 nDirWS = TransformObjectToWorldNormal(input.normalOS);  //世界空间法线
                float3 tDirWS = TransformObjectToWorld(input.tangent.xyz);  //世界空间切线
                float3 bDirWS = cross(nDirWS, tDirWS) * input.tangent.w;  //世界空间副切线
                float3 posWS = TransformObjectToWorld(input.positionOS.xyz);  //世界顶点位置
                //构建矩阵
                output.TtoW0 = float4(tDirWS.x, bDirWS.x, nDirWS.x, posWS.x);  //x切线,y副切线,z法线,w顶点
                output.TtoW1 = float4(tDirWS.y, bDirWS.y, nDirWS.y, posWS.y);  //x切线,y副切线,z法线,w顶点
                output.TtoW2 = float4(tDirWS.z, bDirWS.z, nDirWS.z, posWS.z);  //x切线,y副切线,z法线,w顶点
                return output;
            }

            half4 frag(Varyings input) : SV_Target
            {
                float4 baseColor = SAMPLE_TEXTURE2D(_Diffuse, sampler_Diffuse, input.uv);
                float4 lightMap = SAMPLE_TEXTURE2D(_LightMap, sampler_LightMap, input.uv);

                Light light = GetMainLight();
                float3 nDirTS = UnpackNormal(SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, input.uv)).rgb;  //切线空间法线(采样法线贴图并解码)
                float3 normalWS = normalize(half3(dot(input.TtoW0.xyz, nDirTS), dot(input.TtoW1.xyz, nDirTS), dot(input.TtoW2.xyz, nDirTS)));
                float3 posWS = float3(input.TtoW0.w, input.TtoW1.w, input.TtoW2.w);  //世界空间顶点
                float3 lDirWS= normalize(light.direction);  //世界光源方向(平行光)
                float3 vDirWS = normalize(_WorldSpaceCameraPos.xyz - posWS.xyz);  //世界观察方向
                float3 hDirWS = normalize(vDirWS + lDirWS) ;  //半角方向
                float3 normalVS = normalize(mul((float3x3)UNITY_MATRIX_V, normalWS));  //世界空间法线转观察空间法线
                
                float NdotL = dot(normalWS, lDirWS);
                float NdotH = dot(normalWS, hDirWS);  //Blinn-Phong
                float NdotV = dot(normalWS, vDirWS);  //菲涅尔
                float4 color = body(NdotL, NdotH, NdotV, baseColor, lightMap, normalVS);
                
                return color;
            }
            ENDHLSL
        }
    }
}

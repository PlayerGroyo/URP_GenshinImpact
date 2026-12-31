using UnityEditor;

internal static class HlslShaderMenu
{
    [MenuItem("Assets/Create/Shader/HLSL Shader", false, 86)]
    private static void CreateShader()
    {
        string templatePath = AssetDatabase.GUIDToAssetPath("724889a4072e4cec890502462ba747ee");
        ProjectWindowUtil.CreateScriptAssetFromTemplateFile(templatePath, "NewHLSLShader.shader");
    }
}

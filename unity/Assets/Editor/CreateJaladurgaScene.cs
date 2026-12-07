using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace Vijaykshetra
{
    public static class CreateJaladurgaScene
    {
        [MenuItem("Vijaykshetra/Create or Open Jaladurga Scene")]
        public static void Open()
        {
            const string path = "Assets/Jaladurga.unity";
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;
            if (AssetDatabase.LoadAssetAtPath<SceneAsset>(path) != null)
            {
                EditorSceneManager.OpenScene(path);
                return;
            }
            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            new GameObject("Crossing Preview").AddComponent<CrossingPreview>();
            EditorSceneManager.SaveScene(scene, path);
        }
    }
}

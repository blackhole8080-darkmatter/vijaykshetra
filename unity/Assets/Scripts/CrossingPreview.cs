using UnityEngine;

namespace Vijaykshetra
{
    public sealed class CrossingPreview : MonoBehaviour
    {
        private Crossing mission = new Crossing();
        private Transform cart;
        private GameObject bridge;
        private double accumulator;

        private void Start()
        {
            Block("West bank", new Vector3(-20, -.6f, 0), new Vector3(30, 1, 38), new Color(.67f,.49f,.31f));
            Block("East bank", new Vector3(20, -.6f, 0), new Vector3(30, 1, 38), new Color(.67f,.49f,.31f));
            Block("River", new Vector3(0, -.3f, 0), new Vector3(10, .15f, 38), new Color(.19f,.42f,.46f));
            bridge = Block("Bridge", Vector3.zero, new Vector3(10.5f,.2f,2), new Color(.44f,.24f,.13f));
            Block("Ford", new Vector3(0,-.16f,9), new Vector3(10.5f,.12f,2), new Color(.68f,.61f,.43f));
            Block("Fort", new Vector3(19,1,0), new Vector3(3,2,6), new Color(.71f,.51f,.34f));
            cart = Block("Supply cart", Vector3.zero, new Vector3(1.7f,1,1.1f), new Color(.8f,.55f,.13f)).transform;
            var camera = new GameObject("Tactical Camera").AddComponent<Camera>();
            camera.transform.position = new Vector3(23,31,-31);
            camera.transform.LookAt(new Vector3(0,0,2));
            camera.orthographic = true;
            camera.orthographicSize = 23;
            camera.backgroundColor = new Color(.16f,.22f,.24f);
            camera.clearFlags = CameraClearFlags.SolidColor;
            var sun = new GameObject("Sun").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.transform.rotation = Quaternion.Euler(49,-36,0);
        }

        private void Update()
        {
            const double step = 1.0 / Crossing.TicksPerSecond;
            accumulator += Time.deltaTime;
            while (accumulator >= step)
            {
                mission.Tick();
                accumulator -= step;
            }

            cart.position = new Vector3(mission.X / 1000f - 17, .5f, mission.Z / 1000f);
            bridge.SetActive(mission.BridgeOpen);
        }

        private void OnGUI()
        {
            GUILayout.BeginArea(new Rect(12,12,Mathf.Min(330,Screen.width-24),220), GUI.skin.box);
            GUILayout.Label("Jaladurga · The Last Crossing");
            int water = Mathf.Max(0, Crossing.WaterSeconds - mission.Ticks / Crossing.TicksPerSecond);
            GUILayout.Label($"Water {water}s   Timber {mission.Timber}   Route {(mission.Ford ? "Ford" : "Bridge")}");
            string bridgeState = mission.Repairing ? "Repair en route / underway" : mission.BridgeOpen ? "Bridge open" : "Bridge down";
            GUILayout.Label(mission.Won ? "Water delivered" : mission.Lost ? "The fort ran out of water" : bridgeState);
            GUI.enabled = !mission.Started;
            if (GUILayout.Button("Dispatch cart")) mission.Dispatch();
            GUI.enabled = !mission.Finished && mission.X <= 11800;
            if (GUILayout.Button("Use bridge")) mission.SelectFord(false);
            if (GUILayout.Button("Use ford")) mission.SelectFord(true);
            GUI.enabled = mission.Started && !mission.Finished && !mission.BridgeOpen && !mission.Repairing && mission.Timber >= 2;
            if (GUILayout.Button("Repair bridge · 2 timber")) mission.Repair();
            GUI.enabled = true;
            if (GUILayout.Button("Restart")) mission = new Crossing();
            GUILayout.EndArea();
        }

        private static GameObject Block(string title, Vector3 position, Vector3 size, Color tint)
        {
            var block = GameObject.CreatePrimitive(PrimitiveType.Cube);
            block.name = title;
            block.transform.position = position;
            block.transform.localScale = size;
            block.GetComponent<Renderer>().material.color = tint;
            return block;
        }
    }
}

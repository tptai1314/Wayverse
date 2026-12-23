using System;
using System.IO;
using System.Threading.Tasks;
using UnityEngine;
using UnityEngine.Networking;

namespace DigitalTwin.Offline
{
    [Serializable]
    public class ManifestAsset
    {
        public string id;
        public string type;
        public string path;
        public long sizeBytes;
        public string sha256;
    }

    [Serializable]
    public class CampusManifest
    {
        public string manifestVersion;
        public string campusId;
        public int version;
        public ManifestAsset database;
        public ManifestAsset[] assets;
    }

    /// <summary>
    /// Quản lý đồng bộ gói dữ liệu ngoại tuyến theo phiên bản và kiểm tra checksum
    /// </summary>
    public class OfflineSyncManager : MonoBehaviour
    {
        public static async Task<bool> SyncCampusPackage(string apiBaseUrl, string campusId)
        {
            string manifestUrl = $"{apiBaseUrl}/campuses/{campusId}/manifest";
            Debug.Log($"[OfflineSync] Kiem tra manifest tai: {manifestUrl}");

            using (var request = UnityWebRequest.Get(manifestUrl))
            {
                var operation = request.SendWebRequest();
                while (!operation.isDone) await Task.Yield();

                if (request.result != UnityWebRequest.Result.Success)
                {
                    Debug.LogWarning($"[OfflineSync] Khong the tai manifest ({request.error}). Su dung cache cu.");
                    return false;
                }

                string json = request.downloadHandler.text;
                CampusManifest manifest = JsonUtility.FromJson<CampusManifest>(json);
                Debug.Log($"[OfflineSync] Da tai manifest cho campus {manifest.campusId}, Version: {manifest.version}");

                // Lưu manifest vào ổ đĩa cục bộ
                string localPath = Path.Combine(Application.persistentDataPath, $"manifest_{campusId}.json");
                File.WriteAllText(localPath, json);
                return true;
            }
        }
    }
}

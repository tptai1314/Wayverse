using System;
using System.Collections.Generic;
using UnityEngine;

namespace DigitalTwin.Navigation
{
    public enum RoutingProfile
    {
        Normal,
        Accessible,
        AvoidStairs
    }

    [Serializable]
    public class NavNode
    {
        public string id;
        public string floorId;
        public Vector3 position;
        public string nodeType;
    }

    [Serializable]
    public class NavEdge
    {
        public string fromNodeId;
        public string toNodeId;
        public float length;
        public string edgeType; // WALKWAY, STAIRWAY, ELEVATOR
        public bool accessible;
        public float penalty = 1.0f;
    }

    /// <summary>
    /// Thuật toán tìm đường A* đa tầng chạy trực tiếp cục bộ trên thiết bị di động (Offline)
    /// </summary>
    public class AStarRouter : MonoBehaviour
    {
        public static List<Vector3> FindPath(
            NavNode startNode, 
            NavNode endNode, 
            Dictionary<string, List<NavEdge>> adjacencyList,
            Dictionary<string, NavNode> nodesDict,
            RoutingProfile profile)
        {
            var openSet = new HashSet<string> { startNode.id };
            var cameFrom = new Dictionary<string, string>();

            var gScore = new Dictionary<string, float>();
            var fScore = new Dictionary<string, float>();

            foreach (var n in nodesDict.Keys)
            {
                gScore[n] = float.MaxValue;
                fScore[n] = float.MaxValue;
            }

            gScore[startNode.id] = 0;
            fScore[startNode.id] = HeuristicCostEstimate(startNode.position, endNode.position);

            while (openSet.Count > 0)
            {
                string currentId = GetLowestScoreNode(openSet, fScore);
                if (currentId == endNode.id)
                {
                    return ReconstructPath(cameFrom, currentId, nodesDict);
                }

                openSet.Remove(currentId);

                if (!adjacencyList.ContainsKey(currentId)) continue;

                foreach (var edge in adjacencyList[currentId])
                {
                    // Lọc theo Profile tiếp cận
                    if (profile == RoutingProfile.Accessible && !edge.accessible)
                    {
                        continue;
                    }

                    string neighborId = edge.toNodeId;
                    float tentativeGScore = gScore[currentId] + (edge.length * edge.penalty);

                    if (tentativeGScore < gScore[neighborId])
                    {
                        cameFrom[neighborId] = currentId;
                        gScore[neighborId] = tentativeGScore;
                        fScore[neighborId] = gScore[neighborId] + HeuristicCostEstimate(nodesDict[neighborId].position, endNode.position);

                        if (!openSet.Contains(neighborId))
                        {
                            openSet.Add(neighborId);
                        }
                    }
                }
            }

            return null; // Khong tim thay duong di
        }

        private static float HeuristicCostEstimate(Vector3 a, Vector3 b)
        {
            // Trọng số chênh lệch tầng z (phạt đổi tầng)
            float floorPenalty = Mathf.Abs(a.y - b.y) * 3.0f;
            return Vector3.Distance(new Vector3(a.x, 0, a.z), new Vector3(b.x, 0, b.z)) + floorPenalty;
        }

        private static string GetLowestScoreNode(HashSet<string> set, Dictionary<string, float> scores)
        {
            string lowest = null;
            float minVal = float.MaxValue;
            foreach (var id in set)
            {
                if (scores[id] < minVal)
                {
                    minVal = scores[id];
                    lowest = id;
                }
            }
            return lowest;
        }

        private static List<Vector3> ReconstructPath(Dictionary<string, string> cameFrom, string currentId, Dictionary<string, NavNode> nodesDict)
        {
            var totalPath = new List<Vector3> { nodesDict[currentId].position };
            while (cameFrom.ContainsKey(currentId))
            {
                currentId = cameFrom[currentId];
                totalPath.Insert(0, nodesDict[currentId].position);
            }
            return totalPath;
        }
    }
}

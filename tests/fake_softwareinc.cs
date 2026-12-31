// The few pieces of Software Inc. that Alloy's add-on touches, by the names working mods use,
// so the build can compile it the way the game does (C# 3) and see what it says.
using System; using System.Collections.Generic;
namespace UnityEngine { public class Object{} public class GameObject:Object{} public class Component:Object{ public GameObject gameObject{get{return null;}} } public class MonoBehaviour:Component{} public class RectTransform:Component{} public struct Rect{ public Rect(float a,float b,float c,float d){} } public static class Debug{ public static void Log(object o){ Console.WriteLine(o);} } public static class Time{ public static float unscaledDeltaTime=1000f; } namespace UI{ public class Text:Component{ public string text; } } }
public abstract class ModMeta{ public abstract string Name{get;} public abstract void ConstructOptionsScreen(UnityEngine.RectTransform p,bool g); }
public abstract class ModBehaviour:UnityEngine.MonoBehaviour{ public abstract void OnActivate(); public abstract void OnDeactivate(); }
public static class WindowManager{ public static UnityEngine.UI.Text SpawnLabel(){return null;} public static void AddElementToElement(UnityEngine.GameObject a,UnityEngine.GameObject b,UnityEngine.Rect c,UnityEngine.Rect d){} }
public struct SDateTime{ public int Year,Month,Day; public int RealYear{get{return Year+1970;}} public static SDateTime Now(){ var d=new SDateTime(); d.Year=24; d.Month=2; return d;} public int ToInt(){return 7;} }
public class SoftwareProduct{ public string Name="Harbour \"Office\" 3"; public bool Archived; public uint Userbase=12400; public float Price=49.5f; public SDateTime Release; }
public class WorkItem{ public string Name="Beacon Mail 2"; public bool Done; } public class SoftwareWorkItem:WorkItem{}
public class Company{ public string Name="Tidewater Software"; public double Money=4310000.4; public List<SoftwareProduct> Products=new List<SoftwareProduct>{new SoftwareProduct()}; public List<WorkItem> WorkItems=new List<WorkItem>{new SoftwareWorkItem(),new WorkItem()}; }
public class ActorManager{ public List<int> Actors=new List<int>{1,2,3}; public Dictionary<string,int> Teams=new Dictionary<string,int>(); }
public class GameSettings{ public static GameSettings Instance=new GameSettings(); public Company MyCompany=new Company(); public ActorManager sActorManager=new ActorManager(); }
public class TimeOfDay{ public static TimeOfDay Instance=new TimeOfDay(); public static event EventHandler OnMonthPassed; public static void Go(){ if(OnMonthPassed!=null) OnMonthPassed(null,null);} }
static class P{ static void Main(){ var w=new AlloyCompany.AlloyWatch(); w.OnActivate(); TimeOfDay.Go(); w.OnDeactivate(); TimeOfDay.Go(); } }

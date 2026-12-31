// Alloy's company page for Software Inc. (3.3).
//
// A code mod the game compiles itself (C# 3, no files, no network: the game doesn't allow
// either). Once a month, and when you leave, it writes one line about your company to the
// game's own log, and Alloy reads it there (company.py). It changes nothing in the game.
using System;
using System.Globalization;
using System.Text;
using UnityEngine;

namespace AlloyCompany
{
    public class AlloyMeta : ModMeta
    {
        public override string Name { get { return "Alloy company page"; } }
        public override void ConstructOptionsScreen(RectTransform parent, bool inGame)
        {
            UnityEngine.UI.Text label = WindowManager.SpawnLabel();
            label.text = "Shows your company on the Alloy desktop.\nIt only reads: nothing in your game changes.";
            WindowManager.AddElementToElement(label.gameObject, parent.gameObject, new Rect(0, 0, 500, 70), new Rect(0, 0, 0, 0));
        }
    }

    public class AlloyWatch : ModBehaviour
    {
        private bool _on;
        private float _wait;
        private string _last = "";

        public override void OnActivate()
        {
            if (_on) return;
            _on = true;
            _wait = 5f;
            TimeOfDay.OnMonthPassed += OnMonth;
        }

        public override void OnDeactivate()
        {
            if (!_on) return;
            _on = false;
            TimeOfDay.OnMonthPassed -= OnMonth;
        }

        void OnDestroy() { OnDeactivate(); }

        private void OnMonth(object sender, EventArgs args) { Tell(true); }

        // Every two minutes too, so the last figures are there however you leave.
        void Update()
        {
            if (!_on) return;
            _wait -= Time.unscaledDeltaTime;
            if (_wait > 0f) return;
            _wait = 120f;
            Tell(false);
        }

        private void Tell(bool month)
        {
            try
            {
                if (GameSettings.Instance == null || TimeOfDay.Instance == null) return;
                Company mine = GameSettings.Instance.MyCompany;
                if (mine == null) return;
                SDateTime now = SDateTime.Now();
                StringBuilder s = new StringBuilder(1024);
                s.Append("{\"v\":1,\"name\":"); Quote(s, mine.Name);
                s.Append(",\"money\":"); Whole(s, mine.Money);
                s.Append(",\"year\":"); Whole(s, now.RealYear);
                s.Append(",\"month\":"); Whole(s, now.Month);
                if (GameSettings.Instance.sActorManager != null)
                {
                    s.Append(",\"people\":"); Whole(s, GameSettings.Instance.sActorManager.Actors.Count);
                    s.Append(",\"teams\":"); Whole(s, GameSettings.Instance.sActorManager.Teams.Count);
                }
                s.Append(",\"making\":[");
                int n = 0;
                foreach (WorkItem work in mine.WorkItems)
                {
                    if (!(work is SoftwareWorkItem) || work.Done || n >= 6) continue;
                    if (n > 0) s.Append(',');
                    Quote(s, work.Name);
                    n++;
                }
                s.Append("],\"products\":[");
                n = 0;
                foreach (SoftwareProduct product in mine.Products)
                {
                    if (product.Archived || n >= 40) continue;
                    if (n > 0) s.Append(',');
                    s.Append("{\"name\":"); Quote(s, product.Name);
                    s.Append(",\"users\":"); Whole(s, product.Userbase);
                    s.Append(",\"price\":"); Whole(s, product.Price * 100);
                    s.Append(",\"out\":"); Whole(s, product.Release.ToInt());
                    s.Append('}');
                    n++;
                }
                s.Append("]}");
                string line = s.ToString();
                if (!month && line == _last) return;
                _last = line;
                Debug.Log("ALLOY-COMPANY " + line);
            }
            catch (Exception)
            {
                // Another version of the game: say it once, and leave the game alone.
                Debug.Log("ALLOY-COMPANY-STOPPED");
                OnDeactivate();
            }
        }

        private static void Whole(StringBuilder s, double v)
        {
            s.Append(Math.Round(v).ToString("F0", CultureInfo.InvariantCulture));
        }

        private static void Quote(StringBuilder s, string text)
        {
            s.Append('"');
            foreach (char c in text ?? "")
            {
                if (c == '"' || c == '\\') { s.Append('\\'); s.Append(c); }
                else if (c < ' ') s.Append(' ');
                else s.Append(c);
            }
            s.Append('"');
        }
    }
}

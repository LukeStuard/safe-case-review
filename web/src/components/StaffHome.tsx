import { useEffect, useState } from "react";
import { listCases, type CaseSummary, type Status } from "../api";
import { STATUS_LABEL } from "../format";
import { CaseDetailView } from "./CaseDetailView";
import { CaseTable } from "./CaseTable";

const TABS: Status[] = ["PENDING_REVIEW", "APPROVED", "DENIED", "EXPIRED"];

export function StaffHome() {
  const [tab, setTab] = useState<Status>("PENDING_REVIEW");
  const [cases, setCases] = useState<CaseSummary[]>([]);
  const [error, setError] = useState<string>();
  const [openCase, setOpenCase] = useState<string>();
  const [reloadKey, setReloadKey] = useState(0);
  const reload = () => setReloadKey((k) => k + 1);

  useEffect(() => {
    let active = true;
    listCases(tab)
      .then((r) => {
        if (!active) return;
        setCases(r.cases);
        setError(undefined);
      })
      .catch((e: unknown) => active && setError(e instanceof Error ? e.message : String(e)));
    return () => {
      active = false;
    };
  }, [tab, reloadKey]);

  if (openCase) {
    return (
      <CaseDetailView
        caseId={openCase}
        canDecide
        onBack={() => {
          setOpenCase(undefined);
          reload();
        }}
      />
    );
  }

  return (
    <section>
      <h2>CPT review</h2>
      <nav className="tabs">
        {TABS.map((t) => (
          <button key={t} className={t === tab ? "tab active" : "tab"} onClick={() => setTab(t)}>
            {t === "PENDING_REVIEW" ? "Review queue" : STATUS_LABEL[t]}
          </button>
        ))}
      </nav>
      {error && <p className="error">{error}</p>}
      <CaseTable
        cases={cases}
        showStudent
        onOpen={setOpenCase}
        empty={tab === "PENDING_REVIEW" ? "Nothing waiting for review." : "No cases here."}
      />
    </section>
  );
}

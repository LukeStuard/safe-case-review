import type { CaseSummary } from "../api";
import { dateTime } from "../format";
import { StatusBadge } from "./StatusBadge";

interface Props {
  cases: CaseSummary[];
  showStudent: boolean;
  onOpen: (caseId: string) => void;
  empty: string;
}

export function CaseTable({ cases, showStudent, onOpen, empty }: Props) {
  if (cases.length === 0) return <p className="muted">{empty}</p>;

  return (
    <table className="cases">
      <thead>
        <tr>
          <th>Case</th>
          {showStudent && <th>Student</th>}
          <th>Employer</th>
          <th>Submitted</th>
          <th>Status</th>
        </tr>
      </thead>
      <tbody>
        {cases.map((c) => (
          <tr key={c.caseId}>
            <td>
              <button className="link" onClick={() => onOpen(c.caseId)}>
                {c.caseId}
              </button>
            </td>
            {showStudent && <td>{c.studentName}</td>}
            <td>{c.employerName}</td>
            <td>{dateTime(c.submittedAt)}</td>
            <td>
              <StatusBadge status={c.status} />
            </td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

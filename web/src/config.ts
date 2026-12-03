/**
 * Runtime settings, served as /config.json. Terraform writes it from its
 * outputs, so the same build works in any environment and no IDs are
 * baked into the bundle.
 */
export interface AppConfig {
  region: string;
  userPoolId: string;
  clientId: string;
  authDomain: string; // https://<prefix>.auth.<region>.amazoncognito.com
  api: {
    submitCase: string;
    listCases: string;
    decideCase: string;
  };
}

let cached: AppConfig | undefined;

export async function loadConfig(): Promise<AppConfig> {
  if (cached) return cached;
  const res = await fetch("/config.json", { cache: "no-store" });
  if (!res.ok) throw new Error(`Couldn't load /config.json (${res.status})`);
  cached = (await res.json()) as AppConfig;
  return cached;
}

export function config(): AppConfig {
  if (!cached) throw new Error("Config not loaded");
  return cached;
}

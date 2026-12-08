import { createClient } from "@/lib/supabase/client";

export type JournalStat = { createdAt: string; updatedAt: string; pageCount: number };

/**
 * Page counts and dates for the library cards. Reads only plain columns (ids, counts and
 * timestamps), never page content, so nothing here touches encryption or sync.
 */
export async function loadJournalStats(): Promise<Record<string, JournalStat>> {
  const supabase = createClient();
  const { data, error } = await supabase.from("journals").select("id, created_at, updated_at");
  if (error || !data) return {};
  const entries = await Promise.all((data as { id: string; created_at: string; updated_at: string }[]).map(async row => {
    const { count } = await supabase.from("pages").select("id", { count: "exact", head: true }).eq("journal_id", row.id);
    return [row.id, { createdAt: row.created_at, updatedAt: row.updated_at, pageCount: count ?? 0 }] as const;
  }));
  return Object.fromEntries(entries);
}

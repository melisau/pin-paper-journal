"use client";

import { useState } from "react";
import { VISION_CATEGORIES, type JournalTemplate, type MoodEntry, type TodoItem, type VisionCategory, type VisionGoal } from "@/lib/journal-model";
import { MAX_VISION_GOAL_LENGTH, MAX_VISION_GOALS, VISION_CATEGORY_DETAILS } from "@/lib/vision-board";
import { useLanguage } from "@/components/language-switcher";

type TemplateProps = { template?: JournalTemplate; title?: string; backgroundVisible?: boolean; borderColor?: string; checks?: boolean[]; todoItems?: TodoItem[]; moodEntries?: MoodEntry[]; weeklyNotes?: string[]; visionGoals?: VisionGoal[]; onVisionAdd?: (category: VisionCategory) => void; onVisionChange?: (id: number, text: string) => void; onVisionToggle?: (id: number) => void; onVisionDelete?: (id: number) => void; onTitleChange?: (title: string) => void; onTodoChange?: (id: number, text: string) => void; onTodoToggle?: (id: number) => void; onTodoAdd?: () => void; onTodoDelete?: (id: number) => void; onMoodChange?: (index: number, entry: MoodEntry) => void; onWeeklyChange?: (index: number, note: string) => void; onToggle?: (index: number) => void; onMoveStart?: (event: React.PointerEvent<HTMLElement>) => void; layout?: { x: number; y: number; width: number; height: number }; readOnly?: boolean };

const moodMarkers=[{marker:"😊",color:"#f1c979"},{marker:"😌",color:"#9fc7ad"},{marker:"😐",color:"#aeb9c8"},{marker:"😔",color:"#a99bc3"},{marker:"",color:"#e6a4a1"}];

export function JournalTemplateLayer({ template = "free", title, backgroundVisible = true, borderColor = "#cdbfb1", checks = [], todoItems = [], moodEntries = [], weeklyNotes = [], visionGoals = [], onVisionAdd, onVisionChange, onVisionToggle, onVisionDelete, onTitleChange, onTodoChange, onTodoToggle, onTodoAdd, onTodoDelete, onMoodChange, onWeeklyChange, onToggle, onMoveStart, layout, readOnly = false }: TemplateProps) {
  const { language, t } = useLanguage();
  const [moodMarker,setMoodMarker]=useState(moodMarkers[0]);
  if (template === "free") return null;
  const count = template === "habit" ? 35 : 7;
  const fallbackTitle = { habit: "Habit tracker", mood: "Mood tracker", weekly: "Weekly plan", todo: "To-do list", vision: "Vision board" }[template];
  const visibleTitle = t(title || fallbackTitle);
  return <section className={`journal-template template-${template}${backgroundVisible ? "" : " template-transparent"}`} aria-label={visibleTitle} style={{ ...(layout ? { left: `${layout.x}%`, top: `${layout.y}%`, width: `${layout.width}%`, height: `${layout.height}%` } : {}), "--template-border": borderColor } as React.CSSProperties}>
    {readOnly ? <h3>{visibleTitle}</h3> : <div className="template-heading"><input aria-label={t("Template title")} value={visibleTitle} maxLength={48} onChange={event => onTitleChange?.(event.target.value)}/><button type="button" className="template-drag-handle" onPointerDown={onMoveStart} aria-label={t("Move template")}>{t("drag to move")}</button></div>}
    {template === "vision" ? <VisionGoals goals={visionGoals} readOnly={readOnly} onAdd={onVisionAdd} onChange={onVisionChange} onToggle={onVisionToggle} onDelete={onVisionDelete}/>
      : template === "weekly" ? <div className="weekly-columns">{["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].map((day, index) => <label key={day}><b>{day === "Sun" && language === "tr" ? t("Sun day") : t(day)}</b>{readOnly ? <span>{weeklyNotes[index] || "—"}</span> : <textarea aria-label={`${day === "Sun" && language === "tr" ? t("Sun day") : t(day)} ${t("note")}`} rows={2} maxLength={120} value={weeklyNotes[index] || ""} placeholder={t("Short note…")} onChange={event => onWeeklyChange?.(index,event.target.value)}/>}</label>)}</div>
      : template === "todo" ? <div className="todo-list">{todoItems.map(item => readOnly ? <div className={item.done ? "checked" : ""} key={item.id}><i/>{item.text}</div> : <div className={item.done ? "checked" : ""} key={item.id}><button type="button" aria-label={`${t(item.done ? "Mark incomplete" : "Complete")} ${item.text || t("task")}`} onClick={() => onTodoToggle?.(item.id)}><i/></button><input aria-label={t("Task text")} value={item.text} placeholder={t("Write a task…")} onChange={event => onTodoChange?.(item.id, event.target.value)}/><button type="button" className="todo-delete" aria-label={`${t("Delete")} ${item.text || t("task")}`} onClick={() => onTodoDelete?.(item.id)}>×</button></div>)}{readOnly ? null : <button type="button" className="todo-add" aria-label={t("Add task")} onClick={onTodoAdd}>＋ {t("Add task")}</button>}</div>
      : template === "mood" ? <div className="mood-tracker">{readOnly ? null : <div className="mood-palette" aria-label={t("Mood marker palette")}>{moodMarkers.map((entry,index)=><button type="button" key={`${entry.marker}-${entry.color}`} className={moodMarker===entry?"active":""} style={{backgroundColor:entry.color}} onClick={()=>setMoodMarker(entry)} aria-label={entry.marker?`${t("Use")} ${entry.marker}`:`${t("Use colour")} ${index+1}`}>{entry.marker}</button>)}</div>}<div className="mood-days">{Array.from({length:31},(_,index)=>{const entry=moodEntries[index];return <button type="button" key={index} disabled={readOnly} onClick={()=>onMoodChange?.(index,moodMarker)} style={{backgroundColor:entry?.color||"transparent"}} aria-label={`${visibleTitle} ${t("day")} ${index+1}`}><small>{index+1}</small><span>{entry?.marker}</span></button>})}</div></div>
      : <div className="tracker-grid">{Array.from({ length: count }, (_, index) => <button type="button" key={index} className={checks[index] ? "checked" : ""} disabled={readOnly} onClick={() => onToggle?.(index)} aria-label={`${visibleTitle} ${t("item")} ${index + 1}`}>{index + 1}</button>)}</div>}
  </section>;
}

type VisionGoalsProps = { goals: VisionGoal[]; readOnly: boolean; onAdd?: (category: VisionCategory) => void; onChange?: (id: number, text: string) => void; onToggle?: (id: number) => void; onDelete?: (id: number) => void };

/** Goal cards grouped by life area. The photos and words of the board are ordinary page items. */
function VisionGoals({ goals, readOnly, onAdd, onChange, onToggle, onDelete }: VisionGoalsProps) {
  const { t } = useLanguage();
  const [category, setCategory] = useState<VisionCategory>("health");
  const full = goals.length >= MAX_VISION_GOALS;
  return <div className="vision-board">
    {readOnly ? null : <div className="vision-add">
      <select aria-label={t("Life area")} value={category} onChange={event => setCategory(event.target.value as VisionCategory)}>
        {VISION_CATEGORIES.map(id => <option key={id} value={id}>{VISION_CATEGORY_DETAILS[id].icon} {t(VISION_CATEGORY_DETAILS[id].label)}</option>)}
      </select>
      <button type="button" disabled={full} onClick={() => onAdd?.(category)}>＋ {t(full ? "Board is full" : "Add goal")}</button>
    </div>}
    {goals.length === 0 ? <p className="vision-empty">{t(readOnly ? "No goals yet." : "Pick a life area and add your first goal.")}</p>
      : <ul className="vision-goals">{goals.map(goal => {
        const details = VISION_CATEGORY_DETAILS[goal.category] ?? VISION_CATEGORY_DETAILS.growth;
        const label = t(details.label);
        return <li key={goal.id} className={`vision-goal vision-${goal.category}${goal.done ? " done" : ""}`} style={{ "--vision-color": details.color } as React.CSSProperties}>
          <span className="vision-goal-area"><span aria-hidden="true">{details.icon}</span>{label}{goal.done ? <b className="vision-done-badge">✓ {t("Achieved")}</b> : null}</span>
          {readOnly ? <p>{goal.text || "—"}</p> : <>
            <textarea aria-label={`${label} ${t("goal")}`} rows={2} maxLength={MAX_VISION_GOAL_LENGTH} value={goal.text} placeholder={t("I want to…")} onChange={event => onChange?.(goal.id, event.target.value)}/>
            <span className="vision-goal-actions">
              <button type="button" className="vision-toggle" aria-pressed={goal.done} aria-label={`${t(goal.done ? "Not yet" : "Mark achieved")}: ${label}`} onClick={() => onToggle?.(goal.id)}>{goal.done ? "↺" : "✓"} <span>{t(goal.done ? "Not yet" : "Done")}</span></button>
              <button type="button" className="vision-delete" aria-label={`${t("Delete")} ${label} ${t("goal")}`} onClick={() => onDelete?.(goal.id)}>×</button>
            </span>
          </>}
        </li>;
      })}</ul>}
  </div>;
}

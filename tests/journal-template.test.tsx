import { useState } from "react";
import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { JournalTemplateLayer } from "@/components/journal-template";
import type { TodoItem, VisionGoal } from "@/lib/journal-model";
import { addVisionGoal } from "@/lib/vision-board";

describe("JournalTemplateLayer", () => {
  it("lets the user rename a habit tracker", () => {
    function Example() {
      const [title, setTitle] = useState("Habit tracker");
      return <JournalTemplateLayer template="habit" title={title} onTitleChange={setTitle}/>;
    }
    render(<Example/>);
    fireEvent.change(screen.getByLabelText("Template title"), { target: { value: "Water tracker" } });
    expect(screen.getByLabelText("Template title")).toHaveValue("Water tracker");
  });

  it("starts a to-do list without fake tasks and grows only when requested", () => {
    function Example() {
      const [items, setItems] = useState<TodoItem[]>([]);
      return <JournalTemplateLayer template="todo" todoItems={items} onTodoAdd={() => setItems(current => [...current, { id: 1, text: "", done: false }])} onTodoChange={(id, text) => setItems(current => current.map(item => item.id === id ? { ...item, text } : item))}/>;
    }
    render(<Example/>);
    expect(screen.queryByLabelText("Task text")).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Add task" }));
    fireEvent.change(screen.getByLabelText("Task text"), { target: { value: "Buy flowers" } });
    expect(screen.getByLabelText("Task text")).toHaveValue("Buy flowers");
  });

  it("renders 31 individually editable mood days", () => {
    render(<JournalTemplateLayer template="mood"/>);
    expect(screen.getByRole("button", { name: "Mood tracker day 31" })).toBeInTheDocument();
    expect(screen.getAllByRole("button", { name: /Mood tracker day/ })).toHaveLength(31);
  });

  it("accepts short weekly notes instead of check marks", () => {
    function Example() {
      const [notes, setNotes] = useState<string[]>([]);
      return <JournalTemplateLayer template="weekly" weeklyNotes={notes} onWeeklyChange={(index, note) => setNotes(current => { const next = [...current]; next[index] = note; return next; })}/>;
    }
    render(<Example/>);
    fireEvent.change(screen.getByLabelText("Mon note"), { target: { value: "Dentist at 10" } });
    expect(screen.getByLabelText("Mon note")).toHaveValue("Dentist at 10");
    expect(screen.queryByText("planned ✓")).not.toBeInTheDocument();
  });

  it("can render without a template card background", () => {
    render(<JournalTemplateLayer template="habit" backgroundVisible={false} borderColor="#c86478"/>);
    const tracker = screen.getByRole("region", { name: "Habit tracker" });
    expect(tracker).toHaveClass("template-transparent");
    expect(tracker).toHaveStyle({ "--template-border": "#c86478" });
  });

  it("builds a vision board from goal cards in chosen life areas", () => {
    function Example() {
      const [goals, setGoals] = useState<VisionGoal[]>([]);
      return <JournalTemplateLayer template="vision" visionGoals={goals}
        onVisionAdd={category => setGoals(current => addVisionGoal(current, category))}
        onVisionChange={(id, text) => setGoals(current => current.map(goal => goal.id === id ? { ...goal, text } : goal))}
        onVisionToggle={id => setGoals(current => current.map(goal => goal.id === id ? { ...goal, done: !goal.done } : goal))}
        onVisionDelete={id => setGoals(current => current.filter(goal => goal.id !== id))}/>;
    }
    render(<Example/>);
    expect(screen.getByRole("region", { name: "Vision board" })).toBeInTheDocument();
    expect(screen.getByText("Pick a life area and add your first goal.")).toBeInTheDocument();
    fireEvent.change(screen.getByLabelText("Life area"), { target: { value: "travel" } });
    fireEvent.click(screen.getByRole("button", { name: /Add goal/ }));
    fireEvent.change(screen.getByLabelText("Travel goal"), { target: { value: "See the northern lights" } });
    expect(screen.getByLabelText("Travel goal")).toHaveValue("See the northern lights");
    fireEvent.click(screen.getByRole("button", { name: /Mark achieved/ }));
    expect(screen.getByText(/Achieved/)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /Not yet/ })).toHaveAttribute("aria-pressed", "true");
    fireEvent.click(screen.getByRole("button", { name: "Delete Travel goal" }));
    expect(screen.queryByLabelText("Travel goal")).not.toBeInTheDocument();
  });

  it("moves, resizes and recolours a goal note; the board has no nested card", () => {
    function Example() {
      const [goals, setGoals] = useState<VisionGoal[]>([{ id: 1, category: "love", text: "x", done: false }]);
      return <JournalTemplateLayer template="vision" visionGoals={goals}
        onVisionMove={(id, patch) => setGoals(current => current.map(goal => goal.id === id ? { ...goal, ...patch } : goal))}
        onVisionColor={(id, color) => setGoals(current => current.map(goal => goal.id === id ? { ...goal, color } : goal))}/>;
    }
    const { container } = render(<Example/>);
    const note = container.querySelector(".vision-goal") as HTMLElement;
    expect(note.style.width).toBe("42%");
    fireEvent.click(screen.getByRole("button", { name: "Larger: Love" }));
    expect(note.style.width).toBe("48%");
    fireEvent.click(screen.getByRole("button", { name: "Colour #f7b7a3" }));
    expect(note.style.getPropertyValue("--vision-color")).toBe("#f7b7a3");
    expect(container.querySelector(".template-heading")).toBeNull();
  });

  it("shows vision goals read-only on the facing page", () => {
    render(<JournalTemplateLayer template="vision" readOnly visionGoals={[{ id: 1, category: "home", text: "A garden", done: true }]}/>);
    expect(screen.getByText("A garden")).toBeInTheDocument();
    expect(screen.queryByLabelText("Life area")).not.toBeInTheDocument();
    expect(screen.queryByRole("textbox")).not.toBeInTheDocument();
  });
});

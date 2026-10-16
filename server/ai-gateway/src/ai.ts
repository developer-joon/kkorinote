import Anthropic from "@anthropic-ai/sdk";
import { STRUCTURE_SCHEMA, systemPrompt, userContent } from "./prompts";
import { type AIRequest, type Env, HttpError, LIMITS } from "./types";

export interface ModelResult {
  text: string;
  candidates?: unknown[];
  model: string;
  inputTokens: number;
  outputTokens: number;
}

/** 서버 측 폴백("default")은 Opus·Sonnet·Fable 계열에서만 쓴다(Haiku는 지원하지 않음). */
function supportsServerFallback(model: string): boolean {
  return /^claude-(opus|sonnet|fable)-/.test(model);
}

export async function runModel(env: Env, request: AIRequest, model: string): Promise<ModelResult> {
  const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY, timeout: 25_000, maxRetries: 1 });
  const structured = request.feature === "structure_note";
  const fallback = supportsServerFallback(model);
  try {
    const response = await client.beta.messages.create({
      model,
      max_tokens: LIMITS.maxOutputTokens,
      ...(fallback ? { betas: ["server-side-fallback-2026-07-01"], fallbacks: "default" as const } : {}),
      system: [{ type: "text", text: systemPrompt(request.feature, request.locale), cache_control: { type: "ephemeral" } }],
      messages: [{ role: "user", content: userContent(request) }],
      output_config: {
        effort: request.tier === "advanced" ? "medium" : "low",
        ...(structured ? { format: { type: "json_schema" as const, schema: STRUCTURE_SCHEMA as unknown as Record<string, unknown> } } : {}),
      },
    });
    if (response.stop_reason === "refusal") throw new HttpError(422, "refused");
    const text = response.content.flatMap((block) => (block.type === "text" ? [block.text] : [])).join("\n").trim();
    if (!text) throw new HttpError(502, "empty_response");
    const result: ModelResult = {
      text,
      model: response.model,
      inputTokens: response.usage.input_tokens + (response.usage.cache_read_input_tokens ?? 0) + (response.usage.cache_creation_input_tokens ?? 0),
      outputTokens: response.usage.output_tokens,
    };
    if (structured) {
      const parsed = JSON.parse(text) as { candidates?: unknown[] };
      result.candidates = Array.isArray(parsed.candidates) ? parsed.candidates : [];
      result.text = "";
    }
    return result;
  } catch (error) {
    if (error instanceof HttpError) throw error;
    if (error instanceof Anthropic.RateLimitError) throw new HttpError(503, "provider_busy");
    if (error instanceof Anthropic.APIConnectionTimeoutError) throw new HttpError(504, "timeout");
    if (error instanceof Anthropic.APIError) throw new HttpError(502, "provider_error");
    if (error instanceof SyntaxError) throw new HttpError(502, "malformed_output");
    throw error;
  }
}

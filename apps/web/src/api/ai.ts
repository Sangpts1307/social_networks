import { ApiError } from './auth'
import type { KnowledgeItem, QuestionSummary } from './learning'

const API_BASE = (import.meta.env.VITE_API_BASE_URL ?? '/api').replace(/\/$/, '')

export interface RankedSource {
  source_type: 'document' | 'question'
  source_id: string
  title: string
  version_id: string
  score: number
  citation: { page: number; offset: number; excerpt: string }
}

export async function searchKnowledge(token: string, query: string): Promise<{
  data: { ranked_sources: RankedSource[]; documents: KnowledgeItem[]; questions: QuestionSummary[] }
  meta: { mode: string }
}> {
  let response: Response
  try {
    response = await fetch(`${API_BASE}/v1/ai/search?q=${encodeURIComponent(query)}`, {
      headers: { Accept: 'application/json', Authorization: `Bearer ${token}` }
    })
  } catch {
    throw new ApiError('Không thể kết nối dịch vụ tìm kiếm tri thức.', 0)
  }
  const body = await response.json().catch(() => ({})) as { message?: string }
  if (!response.ok) throw new ApiError(body.message ?? 'Tìm kiếm tri thức thất bại.', response.status)
  return body as { data: { ranked_sources: RankedSource[]; documents: KnowledgeItem[]; questions: QuestionSummary[] }; meta: { mode: string } }
}

export async function relatedKnowledge(token: string, type: 'document' | 'question', id: string): Promise<{
  data: { source_type: 'document' | 'question'; source_id: string; title: string; shared_concepts: string[] }[]
}> {
  const response = await fetch(`${API_BASE}/v1/ai/curation/sources/${type}/${encodeURIComponent(id)}/related`, {
    headers: { Accept: 'application/json', Authorization: `Bearer ${token}` }
  })
  if (!response.ok) return { data: [] }
  return response.json()
}

export interface SourceGraphNode {
  id: string
  type: string
  label: string
}

export interface SourceGraphEdge {
  from: string
  to: string
  type: string
  evidence?: string
}

export async function fetchSourceGraph(token: string, type: 'document' | 'question', id: string): Promise<{
  data: {
    source: { type: 'document' | 'question'; id: string }
    nodes: SourceGraphNode[]
    edges: SourceGraphEdge[]
    concepts: { id: string; name: string; description: string }[]
  }
}> {
  const response = await fetch(`${API_BASE}/v1/ai/curation/sources/${type}/${encodeURIComponent(id)}/graph`, {
    headers: { Accept: 'application/json', Authorization: `Bearer ${token}` }
  })
  if (!response.ok) {
    return { data: { source: { type, id }, nodes: [], edges: [], concepts: [] } }
  }
  return response.json()
}

export interface ApprovedGraphResponse {
  data: {
    concepts: {
      id: string
      name: string
      description?: string | null
      evidence?: string | null
      source_type?: string
      source_id?: string
    }[]
    relations: {
      id: string
      from_id: string
      to_id: string
      from_name: string
      to_name: string
      type: string
      evidence?: string | null
    }[]
  }
}

export async function fetchApprovedGraph(token: string): Promise<ApprovedGraphResponse> {
  const response = await fetch(`${API_BASE}/v1/ai/curation/graph/approved`, {
    headers: { Accept: 'application/json', Authorization: `Bearer ${token}` }
  })
  if (!response.ok) {
    return { data: { concepts: [], relations: [] } }
  }
  return response.json()
}

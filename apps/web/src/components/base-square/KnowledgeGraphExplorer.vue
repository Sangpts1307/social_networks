<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { fetchApprovedGraph } from '../../api/ai'
import {
  learningApi,
  type KnowledgeItem,
  type KnowledgeTopic,
  type LearningCourse,
  type QuestionSummary,
} from '../../api/learning'
import { socialApi } from '../../api/social'

type NodeType = 'document' | 'question' | 'answer' | 'person' | 'department' | 'course' | 'topic' | 'concept'

interface GraphNode {
  id: string
  rawId: string
  type: NodeType
  name: string
  code?: string | null
  summary?: string | null
  content?: string | null
  created_at?: string | null
  status?: string | null
  email?: string | null
  department?: string | null
}

interface GraphEdge {
  source: string
  target: string
  relation: string
  evidence?: string | null
}

interface AdjacencyItem {
  other: string
  edge: GraphEdge
}

interface Point {
  x: number
  y: number
}

const props = defineProps<{
  token: string
  documents?: KnowledgeItem[]
  questions?: QuestionSummary[]
  topics?: KnowledgeTopic[]
}>()

const emit = defineEmits<{
  (event: 'open-document', documentId: string): void
  (event: 'open-question', questionId: string): void
}>()

const NODE_COLORS: Record<NodeType, string> = {
  document: '#d49520',
  question: '#5b8def',
  answer: '#45ae8b',
  person: '#9a7ad0',
  department: '#d37d9d',
  course: '#e98c62',
  topic: '#49ad9b',
  concept: '#8b5cf6',
}

const TYPE_NAMES: Record<NodeType, string> = {
  document: 'Tài liệu',
  question: 'Câu hỏi',
  answer: 'Câu trả lời',
  person: 'Người dùng',
  department: 'Phòng ban',
  course: 'Khóa học',
  topic: 'Chủ đề',
  concept: 'Khái niệm',
}

const loading = ref(true)
const loadError = ref('')
const nodes = ref<GraphNode[]>([])
const edges = ref<GraphEdge[]>([])
const nodeById = ref<Map<string, GraphNode>>(new Map())
const adjacency = ref<Map<string, AdjacencyItem[]>>(new Map())

const enabledTypes = ref<Set<NodeType>>(new Set(Object.keys(TYPE_NAMES) as NodeType[]))
const criteria = reactive({
  status: 'all',
  department: 'all',
  topic: 'all',
})
const searchQuery = ref('')
const filtersOpen = ref(false)
const filterToggleEl = ref<HTMLButtonElement | null>(null)
const filtersPopoverEl = ref<HTMLDivElement | null>(null)

const focusId = ref('')
const selectedId = ref('')
const hoverId = ref('')
const scale = ref(1)
const panX = ref(0)
const panY = ref(0)

const svgRef = ref<SVGSVGElement | null>(null)
const isDraggingCanvas = ref(false)
const nodePositions = ref<Map<string, Point>>(new Map())
const pointers = new Map<number, Point>()
let pinchDistance = 0
let canvasDrag: Point | null = null
let nodeDrag: { id: string; x: number; y: number; moved: boolean } | null = null
let blockClick = false

function shorten(value: string | null | undefined, length = 25): string {
  const text = String(value || '')
  return text.length > length ? `${text.slice(0, length - 1)}…` : text
}

function wrapLines(value: string): string[] {
  const words = String(value || '').split(' ')
  const lines = ['']
  for (const word of words) {
    const last = lines.length - 1
    if (`${lines[last]} ${word}`.trim().length > 15 && lines[last] && lines.length < 2) {
      lines.push(word)
    } else {
      lines[last] = `${lines[last]} ${word}`.trim()
    }
  }
  return lines.map(line => shorten(line, 16))
}

function neighbors(id: string): AdjacencyItem[] {
  return adjacency.value.get(id) || []
}

const hasActiveCriteria = computed(() =>
  criteria.status !== 'all' || criteria.department !== 'all' || criteria.topic !== 'all'
)

function matchesCriteria(node: GraphNode | undefined, forList = false): boolean {
  if (!node || !enabledTypes.value.has(node.type)) return false
  if (criteria.status !== 'all') {
    if (['document', 'question', 'answer', 'course'].includes(node.type)) {
      if (node.status !== criteria.status) return false
    } else if (forList) {
      return false
    }
  }
  if (criteria.department !== 'all' && node.id !== criteria.department) {
    const direct = neighbors(node.id).some(i => i.other === criteria.department)
    const viaLinked = neighbors(node.id).some(i => neighbors(i.other).some(j => j.other === criteria.department))
    if (!direct && !viaLinked) return false
  }
  if (criteria.topic !== 'all' && node.id !== criteria.topic) {
    const direct = neighbors(node.id).some(i => i.other === criteria.topic)
    const viaLinked = neighbors(node.id).some(i => neighbors(i.other).some(j => j.other === criteria.topic))
    if (!direct && !viaLinked) return false
  }
  return true
}

const visibleIds = computed<Set<string>>(() => {
  const seed = focusId.value
  const ids = new Set<string>()
  const seedNode = nodeById.value.get(seed)
  if (!seedNode) return ids
  ids.add(seed)

  const caps: Record<NodeType, number> = {
    document: 28,
    course: 8,
    person: 8,
    department: 6,
    topic: 7,
    concept: 18,
    question: 15,
    answer: 15,
  }
  const counts: Partial<Record<NodeType, number>> = { [seedNode.type]: 1 }
  const queue = [seed]

  while (queue.length && ids.size < 75) {
    const current = queue.shift()!
    for (const item of neighbors(current)) {
      if (ids.size >= 75) break
      const nextNode = nodeById.value.get(item.other)
      if (!nextNode || ids.has(item.other)) continue
      if ((counts[nextNode.type] || 0) >= (caps[nextNode.type] || 10)) continue
      ids.add(item.other)
      counts[nextNode.type] = (counts[nextNode.type] || 0) + 1
      queue.push(item.other)
    }
  }

  return new Set([...ids].filter(id => matchesCriteria(nodeById.value.get(id))))
})

const positions = computed<Map<string, Point>>(() => {
  const ids = visibleIds.value
  const map = new Map<string, Point>()
  if (!ids.size) return map

  map.set(focusId.value, { x: 0, y: 0 })
  const depths = new Map<string, number>([[focusId.value, 0]])
  const queue = [focusId.value]

  while (queue.length) {
    const id = queue.shift()!
    const depth = depths.get(id) ?? 0
    for (const item of neighbors(id)) {
      if (!ids.has(item.other) || depths.has(item.other)) continue
      depths.set(item.other, Math.min(depth + 1, 3))
      queue.push(item.other)
    }
  }

  const radii = [0, 250, 530, 795]
  for (let ring = 1; ring <= 3; ring++) {
    const members = [...ids]
      .filter(id => depths.get(id) === ring)
      .sort((a, b) => {
        const na = nodeById.value.get(a)!
        const nb = nodeById.value.get(b)!
        return na.type.localeCompare(nb.type) || na.name.localeCompare(nb.name, 'vi')
      })
    const radius = radii[ring]
    members.forEach((id, index) => {
      const angle = -Math.PI / 2 + (index * 2 * Math.PI) / members.length
      map.set(id, {
        x: Math.cos(angle) * radius,
        y: Math.sin(angle) * radius * 0.78,
      })
    })
  }

  for (const id of ids) {
    if (!map.has(id)) map.set(id, { x: 0, y: 0 })
  }
  for (const [id, point] of nodePositions.value) {
    if (map.has(id)) map.set(id, point)
  }
  return map
})

const visibleEdges = computed(() =>
  edges.value
    .filter(edge => visibleIds.value.has(edge.source) && visibleIds.value.has(edge.target))
    .slice(0, 180)
)

const renderedEdges = computed(() => {
  return visibleEdges.value.map(edge => {
    const from = positions.value.get(edge.source) || { x: 0, y: 0 }
    const to = positions.value.get(edge.target) || { x: 0, y: 0 }
    const dx = to.x - from.x
    const dy = to.y - from.y
    const distance = Math.max(1, Math.hypot(dx, dy))
    const startRadius = 55
    const endRadius = 60
    const x1 = from.x + (dx / distance) * startRadius
    const y1 = from.y + (dy / distance) * startRadius
    const x2 = to.x - (dx / distance) * endRadius
    const y2 = to.y - (dy / distance) * endRadius
    const showLabel = edge.relation !== 'LIÊN_QUAN' && ['SỞ_HỮU', 'PHÂN_LOẠI', 'CÓ_KHÁI_NIỆM', 'THUỘC_CHỦ_ĐỀ'].includes(edge.relation)
    return {
      edge,
      x1,
      y1,
      x2,
      y2,
      showLabel,
      labelText: edge.relation.replaceAll('_', ' ').toLocaleLowerCase('vi'),
    }
  })
})

const degreeMap = computed(() => {
  const map = new Map<string, number>()
  for (const id of visibleIds.value) {
    map.set(id, visibleEdges.value.filter(edge => edge.source === id || edge.target === id).length)
  }
  return map
})

const activeHighlightId = computed(() => hoverId.value || selectedId.value)

const connectedToActive = computed(() => {
  const active = activeHighlightId.value
  const set = new Set<string>()
  if (!active) return set
  set.add(active)
  for (const edge of visibleEdges.value) {
    if (edge.source === active || edge.target === active) {
      set.add(edge.source)
      set.add(edge.target)
    }
  }
  return set
})

const viewBoxString = computed(() =>
  `${-950 / scale.value - panX.value} ${-760 / scale.value - panY.value} ${1900 / scale.value} ${1520 / scale.value}`
)

const typeStats = computed(() => {
  const counts: Partial<Record<NodeType, number>> = {}
  for (const node of nodes.value) {
    counts[node.type] = (counts[node.type] || 0) + 1
  }
  return (Object.entries(TYPE_NAMES) as [NodeType, string][]).map(([type, label]) => ({
    type,
    label,
    color: NODE_COLORS[type],
    count: counts[type] || 0,
    enabled: enabledTypes.value.has(type),
  }))
})

const departmentOptions = computed(() =>
  nodes.value.filter(n => n.type === 'department').sort((a, b) => a.name.localeCompare(b.name, 'vi'))
)

const topicOptions = computed(() =>
  nodes.value.filter(n => n.type === 'topic').sort((a, b) => a.name.localeCompare(b.name, 'vi'))
)

const filteredResults = computed(() => {
  const query = searchQuery.value.trim().toLocaleLowerCase('vi')
  const order: Partial<Record<NodeType, number>> = { question: 0, document: 1, course: 2 }
  return nodes.value
    .filter(node => {
      if (!matchesCriteria(node, true)) return false
      if (!query) return ['document', 'question', 'course'].includes(node.type)
      const haystack = `${node.name || ''} ${node.code || ''} ${TYPE_NAMES[node.type] || node.type} ${node.department || ''}`.toLocaleLowerCase('vi')
      return haystack.includes(query)
    })
    .sort((a, b) => (query ? 0 : (order[a.type] ?? 9) - (order[b.type] ?? 9)))
})

const selectedNode = computed(() => (selectedId.value ? nodeById.value.get(selectedId.value) : undefined))

const selectedRelations = computed(() => {
  if (!selectedNode.value) return []
  return neighbors(selectedNode.value.id)
    .filter(item => nodeById.value.has(item.other))
    .slice(0, 30)
    .map(item => ({
      other: nodeById.value.get(item.other)!,
      edge: item.edge,
    }))
})

const selectedCreator = computed(() =>
  selectedRelations.value.find(r => r.other.type === 'person')?.other
)

const selectedDepartment = computed(() =>
  selectedRelations.value.find(r => r.other.type === 'department')?.other
)

function toggleType(type: NodeType) {
  const next = new Set(enabledTypes.value)
  if (next.has(type)) next.delete(type)
  else next.add(type)
  enabledTypes.value = next
  ensureFocusVisible()
}

function ensureFocusVisible() {
  if (!matchesCriteria(nodeById.value.get(focusId.value))) {
    const first = nodes.value.find(n => matchesCriteria(n, true)) || nodes.value.find(n => matchesCriteria(n))
    if (first) focusId.value = first.id
  }
}

function resetFilters() {
  criteria.status = 'all'
  criteria.department = 'all'
  criteria.topic = 'all'
  enabledTypes.value = new Set(Object.keys(TYPE_NAMES) as NodeType[])
  ensureFocusVisible()
}

function selectNode(id: string) {
  if (!nodeById.value.has(id)) return
  selectedId.value = id
}

function openCluster(id: string) {
  if (!nodeById.value.has(id)) return
  focusId.value = id
  nodePositions.value = new Map()
  scale.value = 1
  panX.value = 0
  panY.value = 0
  selectedId.value = id
}

function jumpToNode(id: string) {
  if (visibleIds.value.has(id)) selectNode(id)
  else openCluster(id)
}

function zoomAt(factor: number, clientX: number, clientY: number) {
  const svg = svgRef.value
  if (!svg) return
  const box = svg.getBoundingClientRect()
  if (!box.width || !box.height) return
  const ratioX = (clientX - box.left) / box.width - 0.5
  const ratioY = (clientY - box.top) / box.height - 0.5
  const next = Math.max(0.55, Math.min(4, scale.value * factor))
  panX.value += ratioX * 1900 * (1 / next - 1 / scale.value)
  panY.value += ratioY * 1520 * (1 / next - 1 / scale.value)
  scale.value = next
}

function zoomCenter(factor: number) {
  const svg = svgRef.value
  if (!svg) return
  const box = svg.getBoundingClientRect()
  zoomAt(factor, box.left + box.width / 2, box.top + box.height / 2)
}

function resetView() {
  scale.value = 1
  panX.value = 0
  panY.value = 0
}

function handlePointerDown(event: PointerEvent) {
  const svg = svgRef.value
  if (!svg) return
  pointers.set(event.pointerId, { x: event.clientX, y: event.clientY })
  const target = (event.target as Element | null)?.closest('.graph-node') as HTMLElement | null
  if (target && pointers.size === 1) {
    const id = target.dataset.id
    if (id) {
      nodeDrag = { id, x: event.clientX, y: event.clientY, moved: false }
      return
    }
  }
  if (pointers.size === 2) {
    const values = [...pointers.values()]
    pinchDistance = Math.hypot(values[0].x - values[1].x, values[0].y - values[1].y)
    canvasDrag = null
    nodeDrag = null
    svg.setPointerCapture(event.pointerId)
    return
  }
  canvasDrag = { x: event.clientX, y: event.clientY }
  svg.setPointerCapture(event.pointerId)
  isDraggingCanvas.value = true
}

function handlePointerMove(event: PointerEvent) {
  const svg = svgRef.value
  if (!svg || !pointers.has(event.pointerId)) return
  pointers.set(event.pointerId, { x: event.clientX, y: event.clientY })
  if (pointers.size === 2) {
    const values = [...pointers.values()]
    const distance = Math.hypot(values[0].x - values[1].x, values[0].y - values[1].y)
    if (pinchDistance) {
      zoomAt(distance / pinchDistance, (values[0].x + values[1].x) / 2, (values[0].y + values[1].y) / 2)
    }
    pinchDistance = distance
    return
  }
  if (nodeDrag) {
    const dx = event.clientX - nodeDrag.x
    const dy = event.clientY - nodeDrag.y
    if (!nodeDrag.moved && Math.hypot(dx, dy) < 4) return
    if (!nodeDrag.moved) {
      nodeDrag.moved = true
      hoverId.value = nodeDrag.id
      svg.setPointerCapture(event.pointerId)
      isDraggingCanvas.value = true
    }
    const box = svg.getBoundingClientRect()
    const base = positions.value.get(nodeDrag.id)
    if (base && box.width && box.height) {
      const moveX = (dx * 1900) / (box.width * scale.value)
      const moveY = (dy * 1520) / (box.height * scale.value)
      const nextPositions = new Map(nodePositions.value)
      nextPositions.set(nodeDrag.id, { x: base.x + moveX, y: base.y + moveY })
      const linked = new Set(neighbors(nodeDrag.id).map(i => i.other).filter(id => visibleIds.value.has(id)))
      for (const id of linked) {
        const pt = positions.value.get(id)
        if (pt) {
          nextPositions.set(id, { x: pt.x + moveX * 0.35, y: pt.y + moveY * 0.35 })
        }
      }
      nodePositions.value = nextPositions
    }
    nodeDrag.x = event.clientX
    nodeDrag.y = event.clientY
    return
  }
  if (!canvasDrag) return
  const box = svg.getBoundingClientRect()
  if (box.width && box.height) {
    panX.value += ((event.clientX - canvasDrag.x) * 1900) / (box.width * scale.value)
    panY.value += ((event.clientY - canvasDrag.y) * 1520) / (box.height * scale.value)
  }
  canvasDrag = { x: event.clientX, y: event.clientY }
}

function handlePointerUp(event: PointerEvent) {
  if (nodeDrag?.moved) {
    blockClick = true
    window.setTimeout(() => {
      blockClick = false
    }, 80)
  }
  pointers.delete(event.pointerId)
  nodeDrag = null
  canvasDrag = null
  pinchDistance = 0
  hoverId.value = ''
  isDraggingCanvas.value = false
}

function handleWheel(event: WheelEvent) {
  event.preventDefault()
  zoomAt(Math.exp(-event.deltaY * (event.ctrlKey ? 0.012 : 0.0015)), event.clientX, event.clientY)
}

function handleNodeClick(id: string) {
  if (blockClick) {
    blockClick = false
    return
  }
  selectNode(id)
}

function statusLabel(status?: string | null): string {
  const map: Record<string, string> = {
    published: 'Đã xuất bản',
    draft: 'Bản nháp',
    archived: 'Đã lưu trữ',
    open: 'Đang mở (Q&A)',
    closed: 'Đã đóng (Q&A)',
    resolved: 'Đã giải quyết (Q&A)',
  }
  return (status && map[status]) || status || 'Chưa có thông tin'
}

function formattedDate(value?: string | null): string {
  if (!value) return 'Chưa có thông tin'
  const date = new Date(value)
  return Number.isNaN(date.getTime()) ? value : date.toLocaleString('vi-VN', { dateStyle: 'short', timeStyle: 'short' })
}

async function fetchAllDirectoryUsers(token: string) {
  const all = []
  let cursor: string | undefined
  for (let page = 0; page < 10; page++) {
    const res = await socialApi.directoryUsers(token, undefined, cursor).catch(() => null)
    if (!res?.data?.length) break
    all.push(...res.data)
    cursor = res.meta?.next_cursor ?? undefined
    if (!cursor) break
  }
  return all
}

async function buildGraphData() {
  loading.value = true
  loadError.value = ''
  try {
    const [docsRes, questionsRes, topicsRes, coursesRes, allUsers, approvedRes] = await Promise.all([
      props.documents?.length ? Promise.resolve({ data: props.documents }) : learningApi.items(props.token).catch(() => ({ data: [] as KnowledgeItem[] })),
      props.questions?.length ? Promise.resolve({ data: props.questions }) : learningApi.questions(props.token).catch(() => ({ data: [] as QuestionSummary[] })),
      props.topics?.length ? Promise.resolve({ data: props.topics }) : learningApi.topics(props.token).catch(() => ({ data: [] as KnowledgeTopic[] })),
      learningApi.courses(props.token).catch(() => ({ data: [] as LearningCourse[] })),
      fetchAllDirectoryUsers(props.token),
      fetchApprovedGraph(props.token).catch(() => ({ data: { concepts: [], relations: [] } })),
    ])

    const nodeMap = new Map<string, GraphNode>()
    const edgeMap = new Map<string, GraphEdge>()

    const addNode = (type: NodeType, rawId: string, name: string, detail: Partial<GraphNode> = {}): string => {
      const key = `${type}:${rawId}`
      if (!nodeMap.has(key)) {
        nodeMap.set(key, { id: key, rawId, type, name, ...detail })
      } else {
        nodeMap.set(key, { ...nodeMap.get(key)!, ...detail, name: name || nodeMap.get(key)!.name })
      }
      return key
    }

    const link = (from: string | null | undefined, to: string | null | undefined, relation: string, evidence?: string | null) => {
      if (from && to && nodeMap.has(from) && nodeMap.has(to)) {
        edgeMap.set(`${from}|${to}|${relation}`, { source: from, target: to, relation, evidence: evidence ?? null })
      }
    }

    for (const topic of topicsRes.data || []) {
      addNode('topic', topic.id, topic.name, { code: topic.code, summary: topic.description })
    }

    for (const user of allUsers) {
      const deptName = user.primary_org_unit?.name || null
      const deptId = user.primary_org_unit?.id || user.primary_org_unit_id || null
      const personId = addNode('person', user.id, user.display_name || user.employee_code || 'Thành viên', {
        code: user.employee_code,
        summary: user.job_title,
        department: deptName,
      })
      if (deptId && deptName) {
        const deptKey = addNode('department', deptId, deptName, { code: user.primary_org_unit?.code })
        link(personId, deptKey, 'THUỘC_PHÒNG')
      }
    }

    for (const doc of docsRes.data || []) {
      const codeMatch = doc.title?.match(/^(KB-[A-Z]+-\d+) · /u)
      const docKey = addNode('document', doc.id, doc.title, {
        code: codeMatch ? codeMatch[1] : null,
        summary: doc.summary,
        created_at: doc.published_at,
        status: 'published',
      })
      if (doc.org_unit_id && nodeMap.has(`department:${doc.org_unit_id}`)) {
        link(docKey, `department:${doc.org_unit_id}`, 'THUỘC_PHÒNG')
      }
      if (doc.owner_user_id && nodeMap.has(`person:${doc.owner_user_id}`)) {
        link(docKey, `person:${doc.owner_user_id}`, 'DO_NGƯỜI_TẠO')
      }
      if (doc.topic_id) {
        const topicKey = addNode('topic', doc.topic_id, doc.topic_name || 'Chủ đề')
        link(docKey, topicKey, 'THUỘC_CHỦ_ĐỀ')
      }
    }

    for (const question of questionsRes.data || []) {
      const qKey = addNode('question', question.id, question.title, {
        content: question.body_plaintext,
        created_at: question.created_at,
        status: question.question_status,
      })
      if (question.author_user_id && nodeMap.has(`person:${question.author_user_id}`)) {
        link(qKey, `person:${question.author_user_id}`, 'ĐƯỢC_HỎI_BỞI')
      }
      if (question.topic_id) {
        const topicKey = nodeMap.has(`topic:${question.topic_id}`)
          ? `topic:${question.topic_id}`
          : addNode('topic', question.topic_id, 'Chủ đề')
        link(qKey, topicKey, 'THUỘC_CHỦ_ĐỀ')
      }
    }

    for (const course of coursesRes.data || []) {
      const courseKey = addNode('course', course.id, course.title, {
        content: course.description_markdown,
        created_at: course.published_at,
        status: 'published',
      })
      if (course.topic_id) {
        const topicKey = addNode('topic', course.topic_id, course.topic_name || 'Chủ đề')
        link(courseKey, topicKey, 'THUỘC_CHỦ_ĐỀ')
      }
    }

    for (const concept of approvedRes.data?.concepts || []) {
      const sourceKey = `${concept.source_type || ''}:${concept.source_id || ''}`
      if (!concept.id || !concept.name || !nodeMap.has(sourceKey)) continue
      const conceptKey = addNode('concept', concept.id, concept.name, {
        summary: concept.description,
      })
      link(sourceKey, conceptKey, 'CÓ_KHÁI_NIỆM', concept.evidence)
    }

    for (const rel of approvedRes.data?.relations || []) {
      if (!rel.from_id || !rel.to_id || !rel.type) continue
      link(`concept:${rel.from_id}`, `concept:${rel.to_id}`, rel.type, rel.evidence)
    }

    const relevant = new Set<string>()
    for (const node of nodeMap.values()) {
      if (['document', 'question', 'answer', 'course'].includes(node.type)) {
        relevant.add(node.id)
      }
    }
    for (const edge of edgeMap.values()) {
      if (relevant.has(edge.source)) relevant.add(edge.target)
    }
    for (const edge of edgeMap.values()) {
      if (edge.source.startsWith('person:') && relevant.has(edge.source) && edge.target.startsWith('department:')) {
        relevant.add(edge.target)
      }
    }

    const filteredNodes = [...nodeMap.values()].filter(n => relevant.has(n.id))
    const filteredEdges = [...edgeMap.values()].filter(e => relevant.has(e.source) && relevant.has(e.target))

    const adj = new Map<string, AdjacencyItem[]>()
    for (const edge of filteredEdges) {
      if (!adj.has(edge.source)) adj.set(edge.source, [])
      if (!adj.has(edge.target)) adj.set(edge.target, [])
      adj.get(edge.source)!.push({ other: edge.target, edge })
      adj.get(edge.target)!.push({ other: edge.source, edge })
    }

    nodes.value = filteredNodes
    edges.value = filteredEdges
    nodeById.value = new Map(filteredNodes.map(n => [n.id, n]))
    adjacency.value = adj

    const rankedCandidates = [...filteredNodes]
      .filter(n => ['document', 'question', 'topic', 'concept'].includes(n.type))
      .sort((a, b) => (adj.get(b.id)?.length ?? 0) - (adj.get(a.id)?.length ?? 0))

    const defaultFocus =
      rankedCandidates[0]?.id ||
      filteredNodes[0]?.id ||
      ''
    focusId.value = defaultFocus
  } catch (err) {
    loadError.value = err instanceof Error ? err.message : 'Không tải được dữ liệu sơ đồ tri thức.'
  } finally {
    loading.value = false
  }
}

function handleDocumentClick(event: MouseEvent) {
  if (!filtersOpen.value) return
  const target = event.target as Node | null
  if (
    target &&
    !filtersPopoverEl.value?.contains(target) &&
    !filterToggleEl.value?.contains(target)
  ) {
    filtersOpen.value = false
  }
}

onMounted(() => {
  document.addEventListener('click', handleDocumentClick)
  void buildGraphData()
})

onBeforeUnmount(() => {
  document.removeEventListener('click', handleDocumentClick)
})

watch(() => [criteria.status, criteria.department, criteria.topic], () => {
  ensureFocusVisible()
})
</script>

<template>
  <div class="kg-workspace">
    <!-- Left/Main Graph Canvas -->
    <section class="kg-canvas-card">
      <div class="kg-canvas-head">
        <div>
          <h2 class="kg-title">Mạng tri thức liên kết</h2>
          <div class="kg-sub">
            <template v-if="loading">Đang tải dữ liệu…</template>
            <template v-else-if="loadError">{{ loadError }}</template>
            <template v-else>{{ nodes.length }} nút · {{ edges.length }} quan hệ trong dữ liệu · {{ visibleIds.size }} nút đang xem</template>
          </div>
        </div>
        <div class="kg-canvas-actions">
          <div class="kg-stats" aria-label="Số lượng theo loại nút">
            <button
              v-for="stat in typeStats"
              :key="stat.type"
              type="button"
              class="kg-stat"
              :class="{ muted: !stat.enabled }"
              :title="`Bấm để ẩn/hiện ${stat.label}`"
              @click="toggleType(stat.type)"
            >
              <i class="kg-swatch" :style="{ background: stat.color }"></i>
              {{ stat.label }} <b>{{ stat.count }}</b>
            </button>
          </div>
          <button type="button" class="kg-small-btn" title="Thu nhỏ" @click="zoomCenter(1 / 1.3)">−</button>
          <button type="button" class="kg-small-btn" title="Về giữa" @click="resetView">Đặt lại</button>
          <button type="button" class="kg-small-btn" title="Phóng to" @click="zoomCenter(1.3)">+</button>
        </div>
      </div>

      <svg
        ref="svgRef"
        class="kg-svg"
        :class="{ dragging: isDraggingCanvas }"
        :viewBox="viewBoxString"
        role="img"
        aria-label="Sơ đồ mạng các tài liệu, thực thể và quan hệ"
        @pointerdown="handlePointerDown"
        @pointermove="handlePointerMove"
        @pointerup="handlePointerUp"
        @pointercancel="handlePointerUp"
        @wheel="handleWheel"
      >
        <defs>
          <marker id="kg-arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 0 L 10 5 L 0 10 z" fill="#8292a5" />
          </marker>
        </defs>

        <g>
          <line
            v-for="(item, idx) in renderedEdges"
            :key="`${item.edge.source}-${item.edge.target}-${idx}`"
            :x1="item.x1"
            :y1="item.y1"
            :x2="item.x2"
            :y2="item.y2"
            :stroke="item.edge.relation === 'LIÊN_QUAN' ? '#bb8540' : '#8798ab'"
            marker-end="url(#kg-arrow)"
            class="kg-edge"
            :class="{
              highlight: activeHighlightId && (item.edge.source === activeHighlightId || item.edge.target === activeHighlightId),
              dim: Boolean(activeHighlightId) && item.edge.source !== activeHighlightId && item.edge.target !== activeHighlightId,
            }"
          />
        </g>

        <g>
          <template v-for="(item, idx) in renderedEdges" :key="`lbl-${idx}`">
            <text
              v-if="item.showLabel"
              :x="(item.x1 + item.x2) / 2"
              :y="(item.y1 + item.y2) / 2 - 6"
              class="kg-edge-text"
              :class="{
                highlight: activeHighlightId && (item.edge.source === activeHighlightId || item.edge.target === activeHighlightId),
                dim: Boolean(activeHighlightId) && item.edge.source !== activeHighlightId && item.edge.target !== activeHighlightId,
              }"
            >
              {{ item.labelText }}
            </text>
          </template>
        </g>

        <g>
          <g
            v-for="id in visibleIds"
            :key="id"
            :data-id="id"
            tabindex="0"
            role="button"
            :aria-label="nodeById.get(id)?.name"
            class="graph-node kg-node"
            :class="{
              active: id === activeHighlightId,
              connected: id !== activeHighlightId && connectedToActive.has(id),
              dim: Boolean(activeHighlightId) && !connectedToActive.has(id),
            }"
            @pointerenter="hoverId = id"
            @pointerleave="hoverId === id && (hoverId = '')"
            @focus="hoverId = id"
            @blur="hoverId = ''"
            @click="handleNodeClick(id)"
            @dblclick="openCluster(id)"
            @keydown.enter="selectNode(id)"
          >
            <template v-if="nodeById.get(id) && positions.get(id)">
              <path
                v-if="nodeById.get(id)!.type === 'department'"
                :d="`M ${positions.get(id)!.x - 58} ${positions.get(id)!.y} l 29 -50 h 58 l 29 50 l -29 50 h -58 z`"
                fill="#faeaf1"
                :stroke="NODE_COLORS.department"
                stroke-width="3"
              />
              <path
                v-else-if="nodeById.get(id)!.type === 'person'"
                :d="`M ${positions.get(id)!.x} ${positions.get(id)!.y - 56} L ${positions.get(id)!.x + 56} ${positions.get(id)!.y} L ${positions.get(id)!.x} ${positions.get(id)!.y + 56} L ${positions.get(id)!.x - 56} ${positions.get(id)!.y} Z`"
                fill="#f0eafb"
                :stroke="NODE_COLORS.person"
                stroke-width="3"
              />
              <path
                v-else-if="nodeById.get(id)!.type === 'topic'"
                :d="`M ${positions.get(id)!.x} ${positions.get(id)!.y - 58} L ${positions.get(id)!.x + 60} ${positions.get(id)!.y + 48} L ${positions.get(id)!.x - 60} ${positions.get(id)!.y + 48} Z`"
                fill="#e9f7f2"
                :stroke="NODE_COLORS.topic"
                stroke-width="3"
              />
              <rect
                v-else-if="nodeById.get(id)!.type === 'concept'"
                :x="positions.get(id)!.x - 58"
                :y="positions.get(id)!.y - 38"
                width="116"
                height="76"
                rx="22"
                fill="#f3e8ff"
                :stroke="NODE_COLORS.concept"
                stroke-width="3"
              />
              <rect
                v-else-if="['document', 'course', 'answer'].includes(nodeById.get(id)!.type)"
                :x="positions.get(id)!.x - 62"
                :y="positions.get(id)!.y - 48"
                width="124"
                height="96"
                :rx="nodeById.get(id)!.type === 'answer' ? 42 : nodeById.get(id)!.type === 'course' ? 13 : 7"
                :fill="nodeById.get(id)!.type === 'document' ? '#fff4db' : nodeById.get(id)!.type === 'course' ? '#fff0e9' : '#e8f8f0'"
                :stroke="NODE_COLORS[nodeById.get(id)!.type]"
                stroke-width="3"
              />
              <circle
                v-else
                :cx="positions.get(id)!.x"
                :cy="positions.get(id)!.y"
                r="53"
                fill="#e8f0ff"
                :stroke="NODE_COLORS.question"
                stroke-width="3"
              />

              <text :x="positions.get(id)!.x" :y="positions.get(id)!.y + 4" class="kg-label">
                <tspan
                  v-for="(line, lIdx) in wrapLines(nodeById.get(id)!.name)"
                  :key="lIdx"
                  :x="positions.get(id)!.x"
                  :dy="lIdx === 0 ? 0 : 19"
                >
                  {{ line }}
                </tspan>
              </text>

              <text
                v-if="nodeById.get(id)!.type === 'document' && nodeById.get(id)!.code"
                :x="positions.get(id)!.x"
                :y="positions.get(id)!.y - 32"
                class="kg-kind"
              >
                {{ nodeById.get(id)!.code }}
              </text>

              <template v-if="(degreeMap.get(id) || 0) > 4">
                <circle :cx="positions.get(id)!.x + 50" :cy="positions.get(id)!.y - 49" r="16" fill="#334155" />
                <text
                  :x="positions.get(id)!.x + 50"
                  :y="positions.get(id)!.y - 44"
                  text-anchor="middle"
                  fill="#fff"
                  font-size="13"
                  font-weight="700"
                >
                  {{ degreeMap.get(id) }}
                </text>
              </template>
              <title>{{ nodeById.get(id)!.name }}</title>
            </template>
          </g>
        </g>
      </svg>

      <div class="kg-canvas-foot">
        Tròn: câu hỏi · Chữ nhật: tài liệu · Bo tròn: khóa học · Viên thuốc: câu trả lời · Thoi: người dùng · Lục giác: phòng ban · Tam giác: chủ đề · Kéo nút để di chuyển · Chọn để xem nội dung
      </div>
    </section>

    <!-- Right Sidebar: Search/Filter & Read-only Detail -->
    <aside class="kg-sidebar">
      <section class="kg-panel kg-search-panel">
        <h2 class="kg-panel-title">Tìm kiếm tri thức</h2>
        <div class="kg-search-row">
          <input
            v-model="searchQuery"
            type="search"
            class="kg-search"
            placeholder="Tìm câu hỏi, khóa học, tài liệu…"
            autocomplete="off"
          >
          <button
            ref="filterToggleEl"
            type="button"
            class="kg-small-btn kg-filter-toggle"
            :class="{ active: hasActiveCriteria }"
            aria-label="Mở bộ lọc"
            :aria-expanded="filtersOpen"
            title="Lọc loại nội dung"
            @click.stop="filtersOpen = !filtersOpen"
          >
            ☷
          </button>
        </div>

        <div v-if="filtersOpen" ref="filtersPopoverEl" class="kg-filters">
          <div class="kg-filter-head">
            <strong>Bộ lọc</strong>
            <button type="button" class="kg-filter-reset" @click="resetFilters">Đặt lại</button>
          </div>
          <div class="kg-filter-grid">
            <label class="kg-filter-field">
              Trạng thái
              <select v-model="criteria.status">
                <option value="all">Tất cả</option>
                <option value="published">Đã xuất bản</option>
                <option value="open">Đang mở (Q&amp;A)</option>
                <option value="closed">Đã đóng (Q&amp;A)</option>
              </select>
            </label>
            <label class="kg-filter-field">
              Phòng ban
              <select v-model="criteria.department">
                <option value="all">Tất cả</option>
                <option v-for="dept in departmentOptions" :key="dept.id" :value="dept.id">
                  {{ dept.name }}
                </option>
              </select>
            </label>
            <label class="kg-filter-field kg-filter-full">
              Chủ đề
              <select v-model="criteria.topic">
                <option value="all">Tất cả</option>
                <option v-for="topic in topicOptions" :key="topic.id" :value="topic.id">
                  {{ topic.name }}
                </option>
              </select>
            </label>
          </div>
        </div>

        <div class="kg-result-count" role="status">
          {{ filteredResults.length }} kết quả{{ searchQuery.trim() ? ' phù hợp' : '' }}
        </div>

        <div class="kg-list">
          <button
            v-for="node in filteredResults.slice(0, 50)"
            :key="node.id"
            type="button"
            class="kg-result"
            :class="{ active: node.id === selectedId }"
            @click="jumpToNode(node.id)"
          >
            <strong>{{ node.code || TYPE_NAMES[node.type] || node.type }}</strong>
            <span>{{ shorten(node.name, 140) }}</span>
          </button>
          <div v-if="filteredResults.length > 50" class="kg-note">
            Nhập thêm từ khóa để thu hẹp kết quả.
          </div>
        </div>
      </section>

      <section class="kg-panel kg-detail-panel">
        <h2 class="kg-panel-title">Chi tiết</h2>
        <div v-if="!selectedNode" class="kg-detail-body kg-empty">
          Chọn một nút trên sơ đồ để xem nội dung và thông tin liên quan.
        </div>
        <div v-else class="kg-detail-body">
          <h3 class="kg-node-name">{{ selectedNode.name }}</h3>
          <span class="kg-badge">{{ TYPE_NAMES[selectedNode.type] || selectedNode.type }}</span>

          <dl v-if="selectedCreator || selectedDepartment" class="kg-meta">
            <template v-if="selectedCreator">
              <dt>Người tạo</dt>
              <dd>{{ selectedCreator.name }}</dd>
            </template>
            <template v-if="selectedDepartment">
              <dt>Phòng ban</dt>
              <dd>{{ selectedDepartment.name }}</dd>
            </template>
          </dl>

          <p v-if="selectedNode.email" class="kg-muted">{{ selectedNode.email }}</p>

          <dl v-if="selectedNode.type === 'document'" class="kg-meta">
            <dt>Mã</dt>
            <dd>{{ selectedNode.code || 'Chưa có thông tin' }}</dd>
            <dt>Ngày công bố</dt>
            <dd>{{ formattedDate(selectedNode.created_at) }}</dd>
            <dt>Trạng thái</dt>
            <dd>{{ statusLabel(selectedNode.status) }}</dd>
          </dl>

          <p v-else-if="selectedNode.created_at" class="kg-muted">
            Ngày tạo: {{ formattedDate(selectedNode.created_at) }} · {{ statusLabel(selectedNode.status) }}
          </p>

          <div v-if="selectedNode.type === 'document'" class="kg-doc-links">
            <button type="button" class="kg-link-btn" @click="emit('open-document', selectedNode.rawId)">
              Xem chi tiết tài liệu ↗
            </button>
          </div>
          <div v-else-if="selectedNode.type === 'question'" class="kg-doc-links">
            <button type="button" class="kg-link-btn" @click="emit('open-question', selectedNode.rawId)">
              Mở câu hỏi ↗
            </button>
          </div>

          <div v-if="selectedNode.content" class="kg-preview">{{ selectedNode.content }}</div>
          <p v-if="selectedNode.summary" class="kg-summary">{{ selectedNode.summary }}</p>

          <details v-if="selectedRelations.length" class="kg-relations-wrap">
            <summary class="kg-section-title">Quan hệ ({{ selectedRelations.length }})</summary>
            <button
              v-for="(rel, idx) in selectedRelations"
              :key="`${rel.other.id}-${idx}`"
              type="button"
              class="kg-relation"
              @click="jumpToNode(rel.other.id)"
            >
              <small>{{ rel.edge.relation.replaceAll('_', ' ') }} · {{ TYPE_NAMES[rel.other.type] || rel.other.type }}</small>
              <span>{{ shorten(rel.other.name, 55) }}</span>
              <em v-if="rel.edge.evidence" class="kg-evidence">“{{ shorten(rel.edge.evidence, 80) }}”</em>
            </button>
          </details>

          <button
            v-if="selectedNode.id !== focusId"
            type="button"
            class="kg-small-btn kg-recenter-btn"
            @click="openCluster(selectedNode.id)"
          >
            Xem cụm quanh nút này
          </button>
        </div>
      </section>
    </aside>
  </div>
</template>

<style scoped>
.kg-workspace {
  display: grid;
  grid-template-columns: minmax(620px, 1fr) 390px;
  gap: 16px;
  height: calc(100vh - 145px);
  min-height: 580px;
  color: #263244;
}

.kg-panel,
.kg-canvas-card {
  background: #fff;
  border: 1px solid #e5e7eb;
  border-radius: 14px;
  box-shadow: 0 1px 3px #12223a0a;
  overflow: hidden;
}

.kg-canvas-card {
  position: relative;
  display: flex;
  flex-direction: column;
  background: #fbfcfe;
}

.kg-canvas-head {
  min-height: 78px;
  border-bottom: 1px solid #edf0f4;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 10px 18px;
  background: #fff;
}

.kg-title {
  font-size: 15px;
  font-weight: 700;
  margin: 0;
}

.kg-sub {
  font-size: 12px;
  color: #66758a;
  margin-top: 3px;
}

.kg-canvas-actions {
  display: flex;
  align-items: center;
  gap: 7px;
  min-width: 0;
}

.kg-stats {
  display: flex;
  gap: 6px;
  flex-wrap: wrap;
  justify-content: flex-end;
  max-width: 560px;
  margin-right: 8px;
}

.kg-stat {
  display: inline-flex;
  align-items: center;
  border: 1px solid #e2e8f0;
  border-radius: 999px;
  padding: 4px 9px;
  font-size: 11px;
  white-space: nowrap;
  background: #fff;
  color: #263244;
  cursor: pointer;
  transition: opacity 0.15s, background 0.15s, border-color 0.15s;
}

.kg-stat:hover {
  border-color: #94a3b8;
  background: #f8fafc;
}

.kg-stat.muted {
  opacity: 0.38;
  background: #f1f5f9;
  text-decoration: line-through;
}

.kg-stat b {
  margin-left: 4px;
}

.kg-swatch {
  display: inline-block;
  width: 9px;
  height: 9px;
  border-radius: 50%;
  margin-right: 5px;
}

.kg-small-btn {
  border: 1px solid #dce2ea;
  background: #fff;
  border-radius: 7px;
  padding: 6px 10px;
  color: #34445b;
  cursor: pointer;
  font-size: 12px;
  font-weight: 600;
}

.kg-small-btn:hover {
  background: #f6f8fb;
}

.kg-svg {
  flex: 1;
  width: 100%;
  min-height: 400px;
  display: block;
  touch-action: none;
  cursor: grab;
  background-color: #fff;
  background-image:
    linear-gradient(#d9e0e866 1px, transparent 1px),
    linear-gradient(90deg, #d9e0e866 1px, transparent 1px),
    linear-gradient(#c5ced777 1px, transparent 1px),
    linear-gradient(90deg, #c5ced777 1px, transparent 1px);
  background-size: 20px 20px, 20px 20px, 100px 100px, 100px 100px;
}

.kg-svg.dragging {
  cursor: grabbing;
}

.kg-edge {
  stroke-width: 1.8;
  opacity: 0.7;
  transition: opacity 0.2s, stroke-width 0.2s;
}

.kg-edge.highlight {
  stroke: #c16b10 !important;
  stroke-width: 4;
  opacity: 1;
}

.kg-edge.dim {
  opacity: 0.13;
}

.kg-edge-text {
  font-size: 10px;
  font-weight: 700;
  fill: #52647b;
  text-anchor: middle;
  paint-order: stroke;
  stroke: #fff;
  stroke-width: 5px;
  stroke-linejoin: round;
  pointer-events: none;
}

.kg-edge-text.highlight {
  fill: #8c530c;
  font-size: 11px;
}

.kg-edge-text.dim {
  opacity: 0.13;
}

.kg-node {
  cursor: pointer;
  touch-action: none;
}

.kg-node:hover {
  filter: drop-shadow(0 0 9px #eeb663);
}

.kg-node:focus {
  outline: none;
}

.kg-node.active {
  opacity: 1;
  filter: drop-shadow(0 0 12px #f5b642aa);
}

.kg-node.active > circle,
.kg-node.active > rect,
.kg-node.active > path {
  stroke: #b85f09 !important;
  stroke-width: 6 !important;
}

.kg-node.connected {
  opacity: 1;
}

.kg-node.dim {
  opacity: 0.28;
}

.kg-label {
  font-size: 14px;
  font-weight: 700;
  fill: #26364d;
  text-anchor: middle;
  paint-order: stroke;
  stroke: #fff;
  stroke-width: 4px;
  stroke-linejoin: round;
  pointer-events: none;
}

.kg-kind {
  font-size: 11px;
  fill: #56677e;
  text-anchor: middle;
  pointer-events: none;
}

.kg-canvas-foot {
  height: 48px;
  border-top: 1px solid #edf0f4;
  display: flex;
  align-items: center;
  padding: 0 16px;
  overflow: auto;
  white-space: nowrap;
  font-size: 11px;
  color: #52647b;
  background: #fff;
}

.kg-sidebar {
  display: grid;
  grid-template-rows: minmax(280px, 55%) minmax(0, 1fr);
  gap: 16px;
  min-height: 0;
}

.kg-panel {
  padding: 16px;
  min-height: 0;
  display: flex;
  flex-direction: column;
}

.kg-search-panel {
  position: relative;
}

.kg-panel-title {
  font-size: 15px;
  font-weight: 700;
  margin: 0 0 12px;
}

.kg-search-row {
  display: flex;
  gap: 8px;
}

.kg-search {
  min-width: 0;
  flex: 1;
  border: 1px solid #d2d9e2;
  border-radius: 9px;
  padding: 9px 12px;
  outline: none;
  font-size: 13px;
}

.kg-search:focus {
  border-color: #2563eb;
  box-shadow: 0 0 0 3px #dbeafe;
}

.kg-filter-toggle {
  width: 40px;
  font-size: 18px;
  flex: none;
}

.kg-filter-toggle.active {
  border-color: #2563eb;
  color: #2563eb;
  background: #eff6ff;
}

.kg-filters {
  position: absolute;
  z-index: 20;
  top: 94px;
  right: 16px;
  left: 16px;
  padding: 14px;
  background: #fff;
  box-shadow: 0 14px 32px #1b2a4429;
  border: 1px solid #e2e8f0;
  border-radius: 14px;
}

.kg-filter-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 10px;
}

.kg-filter-head strong {
  font-size: 13px;
  color: #1e293b;
}

.kg-filter-reset {
  border: none;
  background: none;
  color: #dc2626;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
}

.kg-filter-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 10px;
}

.kg-filter-field {
  display: grid;
  gap: 5px;
  font-size: 12px;
  font-weight: 600;
  color: #334155;
}

.kg-filter-full {
  grid-column: 1 / -1;
}

.kg-filter-field select {
  width: 100%;
  border: 1px solid #d5dce6;
  border-radius: 8px;
  padding: 7px 9px;
  font-size: 12px;
  font-weight: 500;
  color: #1e293b;
  background: #fff;
  outline: none;
}

.kg-result-count {
  font-size: 12px;
  color: #66758a;
  margin: 10px 0;
}

.kg-list {
  flex: 1;
  overflow: auto;
  min-height: 0;
}

.kg-result {
  display: block;
  width: 100%;
  text-align: left;
  border: 1px solid #e9edf3;
  background: #fff;
  border-radius: 9px;
  padding: 10px 12px;
  color: #263244;
  margin-bottom: 7px;
  cursor: pointer;
}

.kg-result:hover,
.kg-result.active {
  background: #fff7eb;
  border-color: #f1d4aa;
}

.kg-result strong {
  display: block;
  font-size: 11px;
  color: #a15b12;
  margin-bottom: 3px;
}

.kg-result span {
  display: -webkit-box;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
  overflow: hidden;
  line-height: 1.45;
  font-size: 12.5px;
}

.kg-detail-body {
  flex: 1;
  overflow: auto;
  min-height: 0;
}

.kg-empty {
  color: #77869a;
  font-size: 13px;
  padding: 12px 2px;
}

.kg-node-name {
  font-size: 16px;
  font-weight: 700;
  line-height: 1.35;
  margin: 0 0 8px;
  overflow-wrap: anywhere;
}

.kg-badge {
  display: inline-block;
  border-radius: 99px;
  padding: 4px 10px;
  background: #f0f3f8;
  color: #465970;
  font-size: 11px;
  font-weight: 600;
  margin-bottom: 10px;
}

.kg-meta {
  display: grid;
  grid-template-columns: 96px 1fr;
  gap: 8px;
  font-size: 12px;
  margin: 12px 0;
}

.kg-meta dt {
  color: #77869a;
}

.kg-meta dd {
  margin: 0;
  font-weight: 600;
}

.kg-muted {
  font-size: 12px;
  color: #66758a;
  margin: 6px 0;
}

.kg-doc-links {
  margin: 10px 0;
}

.kg-link-btn {
  border: none;
  background: none;
  padding: 0;
  color: #1d4ed8;
  font-size: 12.5px;
  font-weight: 600;
  cursor: pointer;
}

.kg-link-btn:hover {
  text-decoration: underline;
}

.kg-preview {
  font-size: 12px;
  line-height: 1.6;
  color: #465970;
  white-space: pre-wrap;
  max-height: 220px;
  overflow: auto;
  background: #f8fafc;
  border: 1px solid #e8edf4;
  border-radius: 8px;
  padding: 10px;
  margin-top: 8px;
  overflow-wrap: anywhere;
}

.kg-summary {
  font-size: 12.5px;
  line-height: 1.55;
  color: #34445b;
  margin-top: 8px;
}

.kg-relations-wrap {
  margin-top: 14px;
}

.kg-section-title {
  font-weight: 700;
  font-size: 13px;
  cursor: pointer;
  margin-bottom: 8px;
}

.kg-relation {
  border: 1px solid #e9edf2;
  background: #fff;
  border-radius: 8px;
  padding: 8px 10px;
  width: 100%;
  text-align: left;
  margin-bottom: 6px;
  color: #34445b;
  font-size: 12px;
  cursor: pointer;
  display: block;
}

.kg-relation:hover {
  border-color: #d89536;
  background: #fffaf3;
}

.kg-relation small {
  display: block;
  color: #9a641d;
  font-size: 10px;
  font-weight: 700;
  margin-bottom: 2px;
}

.kg-evidence {
  display: block;
  color: #64748b;
  margin-top: 3px;
}

.kg-recenter-btn {
  margin-top: 12px;
}

.kg-note {
  font-size: 11px;
  color: #77869a;
  margin-top: 8px;
}

@media (max-width: 1150px) {
  .kg-workspace {
    grid-template-columns: minmax(440px, 1fr) 330px;
  }
}

@media (max-width: 900px) {
  .kg-workspace {
    display: flex;
    flex-direction: column;
    height: auto;
  }
  .kg-canvas-card {
    height: 600px;
  }
  .kg-sidebar {
    display: flex;
    flex-direction: column;
  }
  .kg-panel {
    max-height: 440px;
  }
}
</style>

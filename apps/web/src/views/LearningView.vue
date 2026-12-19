<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { ApiError, type AuthUser } from '../api/auth'
import { searchKnowledge, relatedKnowledge } from '../api/ai'
import {
  learningApi,
  type KnowledgeItem,
  type KnowledgeTopic,
  type QuestionDetail,
  type QuestionSummary
} from '../api/learning'
import DocumentDetailView from '../components/base-square/DocumentDetailView.vue'
import AskQuestionView from '../components/base-square/AskQuestionView.vue'
import QuestionDetailView from '../components/base-square/QuestionDetailView.vue'
import KnowledgeGraphExplorer from '../components/base-square/KnowledgeGraphExplorer.vue'

type SquareTab = 'questions' | 'knowledge' | 'library' | 'reward' | 'profile' | 'admin' | 'search' | 'graph'

const props = withDefaults(
  defineProps<{
    token: string
    initialTab?: string
    user?: AuthUser | null
  }>(),
  {
    initialTab: 'questions',
    user: null
  }
)

const emit = defineEmits<{
  (event: 'back'): void
  (event: 'logout'): void
  (event: 'change-tab', tab: string): void
}>()

const activeTab = ref<SquareTab>(
  (props.initialTab === 'home' ? 'questions' : (props.initialTab as SquareTab)) || 'questions'
)
const globalSearchQuery = ref('')

// Learning API & Provenance state (kết nối trực tiếp backend)
const topics = ref<KnowledgeTopic[]>([])
const selectedTopicId = ref<string>()
const selectedCategoryId = ref<string>()
const items = ref<KnowledgeItem[]>([])
const selectedItem = ref<KnowledgeItem>()
const showDocumentDetail = ref(false)
const questions = ref<QuestionSummary[]>([])
const selectedQuestion = ref<QuestionDetail>()
const questionSearch = ref('')
const nextCursor = ref<string | null>(null)
const showQuestionComposer = ref(false)
const showQuestionDetail = ref(false)
const loading = ref(true)
const saving = ref(false)
const errorMessage = ref('')
const qaFilter = ref<'following' | 'mine' | 'assigned' | 'answered' | 'unanswered'>('following')
const qaSort = ref<'latest' | 'trending' | 'votes' | 'rewards'>('latest')

const libraryDocs = computed(() => {
  const mapped = items.value.map(item => ({
    id: item.id,
    topic_id: item.topic_id,
    title: item.title,
    summary: item.summary || '',
    type: 'DOCX',
    size: '',
    author: item.topic_name,
    date: formattedDate(item.published_at),
    views: 0,
    downloads: 0,
    isIndexed: true,
  }))
  if (libraryCategory.value === 'ALL') return mapped
  return mapped.filter(doc => doc.topic_id === libraryCategory.value)
})
const libraryCategory = ref('ALL')
const enterpriseSubTab = ref<'search' | 'graph'>(props.initialTab === 'graph' ? 'graph' : 'search')
type RecentDocEntry = { id: string; title: string; topic_name: string; action: 'read' | 'downloaded'; at: string }
const recentDocs = ref<RecentDocEntry[]>([])
const hasSearched = ref(false)
const lastSearchedQuery = ref('')
const leaderboard = ref<{rank: number; name: string; role: string; points: string; avatar: string; badge: string}[]>([])
type SearchResult = { id: string; type: string; typeColor: string; title: string; snippet: string; matchScore: string; relation: string; sourceType: 'document' | 'question' }
const searchResults = ref<SearchResult[]>([])
const searchBusy = ref(false)
const searchMode = ref('')
const searchRelated = ref<{ source_type: 'document' | 'question'; source_id: string; title: string; shared_concepts: string[] }[]>([])
const searchInput = ref('')

function showAlert(text: string): void {
  if (typeof window !== 'undefined') {
    window.alert(text)
  }
}

function message(error: unknown, fallback: string): string {
  return error instanceof ApiError ? error.message : fallback
}

function formattedDate(value: string): string {
  return new Date(value).toLocaleString('vi-VN', { dateStyle: 'short', timeStyle: 'short' })
}

function selectTab(tab: SquareTab | 'home') {
  const targetTab = tab === 'home' ? 'questions' : tab === 'knowledge' ? 'search' : tab
  activeTab.value = targetTab
  if (targetTab === 'search') {
    enterpriseSubTab.value = 'search'
  } else if (targetTab === 'graph') {
    enterpriseSubTab.value = 'graph'
  }
  showDocumentDetail.value = false
  showQuestionComposer.value = false
  showQuestionDetail.value = false
  emit('change-tab', targetTab)
  if (typeof window !== 'undefined') {
    const url = new URL(window.location.href)
    url.searchParams.set('app', 'square')
    url.searchParams.set('tab', targetTab)
    window.history.pushState({ view: 'square', tab: targetTab }, '', url.toString())
  }
}

function switchEnterpriseSubTab(sub: 'search' | 'graph') {
  enterpriseSubTab.value = sub
  const targetTab: SquareTab = sub === 'search' ? 'search' : 'graph'
  activeTab.value = targetTab
  emit('change-tab', targetTab)
  if (typeof window !== 'undefined') {
    const url = new URL(window.location.href)
    url.searchParams.set('app', 'square')
    url.searchParams.set('tab', targetTab)
    window.history.pushState({ view: 'square', tab: targetTab }, '', url.toString())
  }
}

function recentDocsStorageKey(): string {
  return `openhello_recent_docs_${props.user?.id || 'guest'}`
}

function loadRecentDocs(): void {
  if (typeof window === 'undefined') return
  try {
    const raw = window.localStorage.getItem(recentDocsStorageKey())
    if (raw) {
      const parsed = JSON.parse(raw)
      if (Array.isArray(parsed)) recentDocs.value = parsed.slice(0, 10)
    }
  } catch {
    recentDocs.value = []
  }
}

function recordRecentDoc(doc: { id: string; title: string; topic_name?: string }, action: 'read' | 'downloaded'): void {
  if (!doc.id) return
  const next: RecentDocEntry = {
    id: doc.id,
    title: doc.title || 'Tài liệu tri thức',
    topic_name: doc.topic_name || 'Tri thức chung',
    action,
    at: new Date().toISOString(),
  }
  recentDocs.value = [next, ...recentDocs.value.filter(entry => entry.id !== doc.id)].slice(0, 10)
  if (typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(recentDocsStorageKey(), JSON.stringify(recentDocs.value))
    } catch {
      // Ignore storage quota errors
    }
  }
}

async function openDocumentById(documentId: string): Promise<void> {
  const cached = items.value.find(item => item.id === documentId)
  try {
    const detail = (await learningApi.item(props.token, documentId)).data
    selectedItem.value = detail
    recordRecentDoc(detail, 'read')
    showDocumentDetail.value = true
  } catch (error) {
    if (cached) {
      selectedItem.value = cached
      recordRecentDoc(cached, 'read')
      showDocumentDetail.value = true
      return
    }
    errorMessage.value = message(error, 'Không thể mở tài liệu.')
  }
}

function handleGlobalSearch() {
  if (!globalSearchQuery.value.trim()) return
  searchInput.value = globalSearchQuery.value.trim()
  selectTab('search')
  void runKnowledgeSearch()
}

function normalizeSearchText(value: string): string {
  return value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase()
    .trim()
}

function localFallbackSearch(q: string): SearchResult[] {
  const normalizedQuery = normalizeSearchText(q)
  if (!normalizedQuery) return []
  const tokens = normalizedQuery.split(/\s+/).filter(t => t.length >= 2)
  const matchesText = (text: string) => {
    const norm = normalizeSearchText(text)
    if (norm.includes(normalizedQuery)) return true
    return tokens.length > 0 && tokens.some(token => norm.includes(token))
  }

  const docMatches: SearchResult[] = items.value
    .filter(item => matchesText(`${item.title} ${item.summary ?? ''} ${item.topic_name} ${item.category_name ?? ''}`))
    .map(item => ({
      id: item.id,
      type: 'Tài liệu',
      typeColor: 'bg-blue-100 text-blue-700',
      title: item.title,
      snippet: item.summary ?? 'Tài liệu tri thức nội bộ đã công bố.',
      matchScore: 'Từ khóa',
      relation: item.topic_name,
      sourceType: 'document' as const,
    }))

  const questionMatches: SearchResult[] = questions.value
    .filter(item => matchesText(`${item.title} ${item.body_plaintext ?? ''}`))
    .map(item => ({
      id: item.id,
      type: 'Hỏi đáp',
      typeColor: 'bg-emerald-100 text-emerald-700',
      title: item.title,
      snippet: item.body_plaintext ?? '',
      matchScore: 'Từ khóa',
      relation: getTopicName(item),
      sourceType: 'question' as const,
    }))

  return [...docMatches, ...questionMatches]
}

async function runKnowledgeSearch(): Promise<void> {
  const q = searchInput.value.trim()
  if (!q) return
  searchBusy.value = true
  hasSearched.value = true
  lastSearchedQuery.value = q
  errorMessage.value = ''
  try {
    const response = await searchKnowledge(props.token, q)
    searchMode.value = response.meta.mode
    const ranked = response.data.ranked_sources ?? []
    const rankedIds = new Set(ranked.map(item => item.source_id))
    const remoteResults: SearchResult[] = [
      ...ranked.map(item => ({ id: item.source_id, type: 'Tài liệu', typeColor: 'bg-blue-100 text-blue-700', title: item.title, snippet: `Trang ${item.citation.page}: ${item.citation.excerpt}`, matchScore: `${Math.round(item.score * 100)}%`, relation: 'Trích dẫn từ tài liệu', sourceType: 'document' as const })),
      ...(response.data.documents ?? []).filter(item => !rankedIds.has(item.id)).map(item => ({ id: item.id, type: 'Tài liệu', typeColor: 'bg-blue-100 text-blue-700', title: item.title, snippet: item.summary ?? '', matchScore: 'Từ khóa', relation: item.topic_name, sourceType: 'document' as const })),
      ...(response.data.questions ?? []).map(item => ({ id: item.id, type: 'Hỏi đáp', typeColor: 'bg-emerald-100 text-emerald-700', title: item.title, snippet: item.body_plaintext ?? '', matchScore: 'Từ khóa', relation: getTopicName(item), sourceType: 'question' as const })),
    ]
    searchResults.value = remoteResults.length ? remoteResults : localFallbackSearch(q)
  } catch (error) {
    const fallback = localFallbackSearch(q)
    searchResults.value = fallback
    if (fallback.length) {
      searchMode.value = 'lexical'
    } else {
      errorMessage.value = message(error, 'Không thể tìm kiếm tri thức.')
    }
  } finally { searchBusy.value = false }
}

async function openRelatedSource(type: 'document' | 'question', id: string): Promise<void> {
  await openSearchResult({ id, type: type === 'document' ? 'Tài liệu' : 'Hỏi đáp', typeColor: '', title: '', snippet: '', matchScore: '', relation: '', sourceType: type })
}

async function openSearchResult(item: SearchResult): Promise<void> {
  searchRelated.value = (await relatedKnowledge(props.token, item.sourceType, item.id)).data
  if (item.sourceType === 'question') { await selectQuestion(item.id); return }
  await openDocumentById(item.id)
}

// Data loaders
async function loadItems(): Promise<void> {
  loading.value = true
  errorMessage.value = ''
  try {
    const response = await learningApi.items(props.token, selectedTopicId.value)
    items.value = response.data
    if (!items.value.some((item) => item.id === selectedItem.value?.id)) selectedItem.value = items.value[0]
  } catch (error) {
    errorMessage.value = message(error, 'Không thể tải Knowledge Foundation.')
  } finally {
    loading.value = false
  }
}

async function loadQuestions(append = false): Promise<void> {
  loading.value = true
  errorMessage.value = ''
  try {
    const response = await learningApi.questions(props.token, {
      topicId: selectedTopicId.value,
      categoryId: selectedCategoryId.value,
      query: questionSearch.value.trim() || undefined,
      cursor: append ? nextCursor.value ?? undefined : undefined,
    })
    questions.value = append ? [...questions.value, ...response.data] : response.data
    nextCursor.value = response.meta.next_cursor
    if (!questions.value.some((question) => question.id === selectedQuestion.value?.id)) selectedQuestion.value = undefined
  } catch (error) {
    errorMessage.value = message(error, 'Không thể tải hỏi đáp.')
  } finally {
    loading.value = false
  }
}

async function refresh(): Promise<void> {
  loading.value = true
  errorMessage.value = ''
  try {
    topics.value = (await learningApi.topics(props.token)).data
    await loadItems()
    await loadQuestions()
    const ranks = (await learningApi.leaderboard(props.token)).data
    leaderboard.value = ranks.map((row, index) => ({rank: index + 1, name: row.user_id, role: 'Thành viên', points: `${row.points_balance} điểm`, avatar: '', badge: ''}))
  } catch (error) {
    errorMessage.value = message(error, 'Không thể kết nối Learning Service.')
    loading.value = false
  }
}

async function selectQuestion(questionId: string): Promise<void> {
  loading.value = true
  errorMessage.value = ''
  try {
    selectedQuestion.value = (await learningApi.question(props.token, questionId)).data
    showQuestionDetail.value = true
  } catch (error) {
    errorMessage.value = message(error, 'Không thể tải chi tiết câu hỏi.')
  } finally {
    loading.value = false
  }
}

async function submitQuestion(payload: { topicId: string; categoryId: string; title: string; body: string }): Promise<void> {
  if (!payload.topicId || !payload.categoryId || !payload.title.trim() || !payload.body.trim()) {
    errorMessage.value = 'Hãy chọn taxonomy và nhập đầy đủ tiêu đề, nội dung.'
    return
  }
  saving.value = true
  errorMessage.value = ''
  try {
    const created = await learningApi.createQuestion(props.token, { topic_id: payload.topicId, category_id: payload.categoryId, title: payload.title.trim(), body_markdown: payload.body.trim() })
    showQuestionComposer.value = false
    activeTab.value = 'questions'
    await loadQuestions()
    await selectQuestion(created.data.id)
  } catch (error) {
    errorMessage.value = message(error, 'Không thể tạo câu hỏi.')
  } finally {
    saving.value = false
  }
}

async function voteQuestion(questionId: string): Promise<void> {
  try {
    await learningApi.voteQuestion(props.token, questionId, 1)
    await loadQuestions()
    if (selectedQuestion.value?.id === questionId) await selectQuestion(questionId)
  } catch (error) {
    errorMessage.value = message(error, 'Không thể bình chọn câu hỏi.')
  }
}

async function voteAnswer(answerId: string): Promise<void> {
  if (!selectedQuestion.value) return
  try {
    await learningApi.voteAnswer(props.token, answerId, 1)
    await selectQuestion(selectedQuestion.value.id)
  } catch (error) {
    errorMessage.value = message(error, 'Không thể bình chọn câu trả lời.')
  }
}

async function createAnswerFromDetail(body: string): Promise<void> {
  if (!selectedQuestion.value) return
  saving.value = true
  try {
    await learningApi.createAnswer(props.token, selectedQuestion.value.id, body)
    await selectQuestion(selectedQuestion.value.id)
    await loadQuestions()
  } catch (error) {
    errorMessage.value = message(error, 'Không thể gửi câu trả lời.')
  } finally {
    saving.value = false
  }
}

async function handleDownload(documentId: string) {
  const doc = items.value.find(item => item.id === documentId)
  if (doc) {
    recordRecentDoc(doc, 'downloaded')
  }
  try {
    const { data } = await learningApi.documentDownload(props.token, documentId)
    window.open(data.url, '_blank', 'noopener,noreferrer')
  } catch (error) {
    errorMessage.value = message(error, 'Không thể tải tài liệu.')
  }
}

function getScore(q: any): number {
  return 'score' in q ? q.score : q.votes || 0
}

function getAnswerCount(q: any): number {
  return 'answer_count' in q ? q.answer_count : q.answersCount || 0
}

function getFormattedTime(q: any): string {
  return 'created_at' in q ? formattedDate(q.created_at) : q.time || 'vừa xong'
}

function getBodySnippet(q: any): string {
  return q.body_plaintext || q.summary || 'Thông tin chi tiết về câu hỏi chuyên môn...'
}

function getAuthorName(q: any): string {
  if (q.author_name) return q.author_name
  if (q.author) return q.author
  return q.author_user_id || 'Không rõ tác giả'
}

function getAuthorAvatar(_q: any): string {
  return ''
}

function getTopicName(q: any): string {
  const t = topics.value.find((topic) => topic.id === q.topic_id)
  return t ? t.name : 'Kỹ Thuật'
}

function getCategoryName(q: any): string | null {
  const t = topics.value.find((topic) => topic.id === q.topic_id)
  const c = t?.categories.find((cat) => cat.id === q.category_id)
  return c ? c.name : 'Tài liệu'
}

const displayedQuestions = computed(() => {
  let list: any[] = [...questions.value]
  if (selectedTopicId.value) {
    list = list.filter((q: any) => q.topic_id === selectedTopicId.value)
  }
  if (selectedCategoryId.value) {
    list = list.filter((q: any) => q.category_id === selectedCategoryId.value)
  }
  if (qaFilter.value === 'answered') {
    list = list.filter((q: any) => getAnswerCount(q) > 0)
  } else if (qaFilter.value === 'unanswered') {
    list = list.filter((q: any) => getAnswerCount(q) === 0)
  }
  if (qaSort.value === 'votes') {
    list.sort((a: any, b: any) => getScore(b) - getScore(a))
  }
  return list
})

watch(
  () => props.initialTab,
  (newTab) => {
    if (newTab) {
      const normalized = (newTab === 'home' ? 'questions' : newTab) as SquareTab
      activeTab.value = normalized
      if (normalized === 'search' || normalized === 'knowledge') enterpriseSubTab.value = 'search'
      else if (normalized === 'graph') enterpriseSubTab.value = 'graph'
    }
  }
)

onMounted(() => {
  loadRecentDocs()
  void refresh()
})
</script>

<template>
  <div class="min-h-screen text-slate-900 antialiased flex flex-col justify-between bg-[#F8FAFC] font-sans">
    
    <!-- TOP BLUE NAVBAR (CHUẨN 100% ẢNH THỨ 2 & 09-qa-list.html) -->
    <header class="sticky top-0 z-40 bg-[#1D4ED8] text-white shadow-xs flex-shrink-0">
      <div class="max-w-[1440px] mx-auto px-4 lg:px-8 h-14 flex items-center justify-between gap-4">
        
        <!-- Brand & Sub Nav Links -->
        <div class="flex items-center gap-6 overflow-x-auto">
          <!-- Back to Welcome button -->
          <button
            type="button"
            class="flex items-center gap-2 flex-shrink-0 cursor-pointer border-none bg-transparent text-white"
            title="Quay lại cổng Portal"
            @click="emit('back')"
          >
            <div class="w-7 h-7 rounded-full bg-white text-blue-700 flex items-center justify-center font-bold text-xs">
              <span class="material-symbols-outlined text-sm">more_horiz</span>
            </div>
            <span class="text-sm font-extrabold tracking-wider">Openhello</span>
          </button>

          <!-- Main Knowledge Tabs: 3 tabs (Câu hỏi, Tri thức doanh nghiệp, Thư viện) -->
          <nav class="flex items-center gap-1 text-xs font-semibold text-white/80 whitespace-nowrap">
            <button
              type="button"
              class="px-3 py-4 cursor-pointer border-none bg-transparent transition"
              :class="activeTab === 'questions' ? 'text-white font-bold border-b-2 border-white' : 'text-white/80 hover:text-white'"
              @click="selectTab('questions')"
            >
              Câu hỏi
            </button>
            <button
              type="button"
              class="px-3 py-4 cursor-pointer border-none bg-transparent transition"
              :class="activeTab === 'knowledge' || activeTab === 'search' || activeTab === 'graph' ? 'text-white font-bold border-b-2 border-white' : 'text-white/80 hover:text-white'"
              @click="selectTab('search')"
            >
              Tri thức doanh nghiệp
            </button>
            <button
              type="button"
              class="px-3 py-4 cursor-pointer border-none bg-transparent transition"
              :class="activeTab === 'library' ? 'text-white font-bold border-b-2 border-white' : 'text-white/80 hover:text-white'"
              @click="selectTab('library')"
            >
              Thư viện
            </button>
          </nav>
        </div>

        <!-- Right Search, Avatar, Logout -->
        <div class="flex items-center gap-3 flex-shrink-0">
          <div class="relative hidden sm:block">
            <input
              v-model="globalSearchQuery"
              type="text"
              placeholder="Enter để tìm kiếm"
              class="w-56 pl-3 pr-8 py-1.5 bg-blue-800/60 focus:bg-white text-white focus:text-slate-900 placeholder-white/60 text-xs rounded-full border border-blue-400/40 focus:border-white outline-none transition"
              @keyup.enter="handleGlobalSearch"
            >
            <span
              class="material-symbols-outlined absolute right-2.5 top-2 text-white/60 text-base cursor-pointer"
              @click="handleGlobalSearch"
            >
              search
            </span>
          </div>

          <button
            type="button"
            class="p-0.5 rounded-full hover:ring-2 hover:ring-white border-none bg-transparent cursor-pointer"
            title="Xem hồ sơ cá nhân"
            @click="selectTab('profile')"
          >
            <img
              src="https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=80&auto=format&fit=crop&q=80"
              alt="Avatar"
              class="w-7 h-7 rounded-full object-cover"
            >
          </button>

          <button
            type="button"
            class="p-1 text-white/80 hover:text-white cursor-pointer border-none bg-transparent"
            title="Đăng xuất khỏi hệ thống"
            @click="emit('logout')"
          >
            <span class="material-symbols-outlined text-base">logout</span>
          </button>
        </div>

      </div>
    </header>

    <!-- SUB-VIEWS CONTAINER (GIỮ NGUYÊN MENU TRÊN CÙNG, CHUYỂN TAB MƯỢT MÀ) -->
    
    <!-- MODALS / SUB-SCREENS CHO QUESTIONS -->
    <DocumentDetailView
      v-if="showDocumentDetail && selectedItem"
      :item="selectedItem"
      :token="token"
      :related="searchRelated"
      @open-related="openRelatedSource"
      @back="showDocumentDetail = false"
      @refresh="refresh"
      @ask="showQuestionComposer = true"
    />
    
    <AskQuestionView
      v-else-if="showQuestionComposer"
      :topics="topics"
      :saving="saving"
      :error-message="errorMessage"
      @back="showQuestionComposer = false"
      @submit="submitQuestion"
    />
    
    <QuestionDetailView
      v-else-if="showQuestionDetail && selectedQuestion"
      :question="selectedQuestion"
      :topics="topics"
      :saving="saving"
      :error-message="errorMessage"
      @back="showQuestionDetail = false"
      @vote-question="voteQuestion"
      @vote-answer="voteAnswer"
      @answer="createAnswerFromDetail"
    />

    <!-- TAB: CÂU HỎI Q&A & QUẢN TRỊ TRI THỨC (09-qa-list.html) -->
    <main
      v-else-if="activeTab === 'questions'"
      class="max-w-[1440px] mx-auto px-4 lg:px-8 py-6 flex-1 w-full grid grid-cols-1 md:grid-cols-12 gap-6"
    >
      <!-- LEFT SIDEBAR: ĐẶT CÂU HỎI & BỘ LỌC CHUẨN 09-qa-list.html -->
      <aside class="md:col-span-3 space-y-4 text-xs">
        <!-- Big Blue Ask Question Button -->
        <button
          type="button"
          class="w-full py-2.5 bg-blue-600 hover:bg-blue-700 text-white font-bold text-xs uppercase tracking-wider text-center block rounded-md shadow-xs transition cursor-pointer border-none"
          @click="showQuestionComposer = true"
        >
          ĐẶT CÂU HỎI
        </button>

        <!-- Left Navigation Menu Items (Chuẩn 09-qa-list.html) -->
        <nav class="bg-white rounded-lg border border-slate-200 p-2 shadow-xs space-y-0.5 text-xs font-semibold text-slate-700">
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 rounded-md border-none cursor-pointer text-left transition"
            :class="qaFilter === 'following' ? 'bg-slate-100 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="qaFilter = 'following'"
          >
            <span class="material-symbols-outlined text-base" :class="qaFilter === 'following' ? 'text-blue-600' : 'text-slate-400'">help</span>
            <span>Đang theo dõi</span>
          </button>
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 rounded-md border-none cursor-pointer text-left transition"
            :class="qaFilter === 'mine' ? 'bg-slate-100 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="qaFilter = 'mine'"
          >
            <span class="material-symbols-outlined text-base" :class="qaFilter === 'mine' ? 'text-blue-600' : 'text-slate-400'">person</span>
            <span>Câu hỏi của tôi</span>
          </button>
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 rounded-md border-none cursor-pointer text-left transition"
            :class="qaFilter === 'assigned' ? 'bg-slate-100 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="qaFilter = 'assigned'"
          >
            <span class="material-symbols-outlined text-base" :class="qaFilter === 'assigned' ? 'text-blue-600' : 'text-slate-400'">task_alt</span>
            <span>Giao cho tôi</span>
          </button>
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 rounded-md border-none cursor-pointer text-left transition"
            :class="qaFilter === 'answered' ? 'bg-slate-100 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="qaFilter = 'answered'"
          >
            <span class="material-symbols-outlined text-base" :class="qaFilter === 'answered' ? 'text-blue-600' : 'text-slate-400'">check_circle</span>
            <span>Đã được trả lời</span>
          </button>
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 rounded-md border-none cursor-pointer text-left transition"
            :class="qaFilter === 'unanswered' ? 'bg-slate-100 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="qaFilter = 'unanswered'"
          >
            <span class="material-symbols-outlined text-base" :class="qaFilter === 'unanswered' ? 'text-blue-600' : 'text-slate-400'">help_outline</span>
            <span>Chưa được trả lời</span>
          </button>
          
          <div class="pt-2 my-1 border-t border-slate-100"></div>

          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 hover:bg-slate-50 rounded-md border-none bg-transparent cursor-pointer text-left text-slate-700 text-xs"
            @click="showAlert('Xem các câu hỏi bạn đã bình chọn.')"
          >
            <span class="material-symbols-outlined text-base text-slate-400">how_to_vote</span>
            <span>Bình chọn của tôi</span>
          </button>
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 hover:bg-slate-50 rounded-md border-none bg-transparent cursor-pointer text-left text-slate-700 text-xs"
            @click="showAlert('Xem các câu hỏi bạn đã đánh dấu lưu trữ.')"
          >
            <span class="material-symbols-outlined text-base text-slate-400">bookmark</span>
            <span>Đánh dấu của tôi</span>
          </button>
          <button
            type="button"
            class="w-full flex items-center gap-2.5 px-3 py-2 hover:bg-slate-50 rounded-md border-none bg-transparent cursor-pointer text-left text-slate-700 text-xs"
            @click="showAlert('Xem các câu hỏi từ nhóm làm việc của bạn.')"
          >
            <span class="material-symbols-outlined text-base text-slate-400">groups</span>
            <span>Từ nhóm của tôi</span>
          </button>
        </nav>

        <!-- Taxonomy Topics Filter -->
        <div class="bg-white rounded-lg border border-slate-200 p-3 shadow-xs space-y-1">
          <span class="font-bold text-slate-400 uppercase text-[10px] tracking-wider px-2 block mb-1">CHỦ ĐỀ TRI THỨC</span>
          <button
            type="button"
            class="w-full text-left px-2.5 py-1.5 rounded transition cursor-pointer border-none"
            :class="!selectedTopicId ? 'bg-blue-50 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="selectedTopicId = undefined"
          >
            Tất cả chủ đề
          </button>
          
          <div v-for="topic in topics" :key="topic.id">
            <button
              type="button"
              class="w-full text-left px-2.5 py-1.5 rounded transition cursor-pointer border-none font-medium"
              :class="selectedTopicId === topic.id ? 'bg-blue-50 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
              @click="selectedTopicId = topic.id"
            >
              {{ topic.name }}
            </button>
            <div v-if="selectedTopicId === topic.id" class="pl-3 space-y-1 mt-1">
              <button
                v-for="cat in topic.categories"
                :key="cat.id"
                type="button"
                class="block w-full text-left text-[11px] py-1 px-2 rounded hover:text-blue-700 border-none bg-transparent cursor-pointer"
                :class="selectedCategoryId === cat.id ? 'text-blue-700 font-bold bg-blue-50/50' : 'text-slate-500'"
                @click="selectedCategoryId = cat.id"
              >
                › {{ cat.name }}
              </button>
            </div>
          </div>
        </div>
      </aside>

      <!-- CENTER: QUESTIONS STREAM (CHUẨN 09-qa-list.html) -->
      <section class="md:col-span-6 space-y-4 text-xs">
        <!-- Header & Sort Tabs -->
        <div class="flex flex-col sm:flex-row sm:items-center justify-between pb-2 border-b border-slate-200 gap-2">
          <div>
            <h1 class="text-base font-bold text-slate-900 leading-tight">Câu hỏi</h1>
            <span class="text-xs text-slate-500 font-mono">{{ displayedQuestions.length }} câu hỏi</span>
          </div>

          <div class="flex items-center gap-4 text-xs font-bold text-slate-500">
            <button
              type="button"
              class="border-none bg-transparent cursor-pointer pb-1 transition font-bold"
              :class="qaSort === 'latest' ? 'text-blue-600 border-b-2 border-blue-600' : 'hover:text-slate-900'"
              @click="qaSort = 'latest'"
            >
              MỚI NHẤT
            </button>
            <button
              type="button"
              class="border-none bg-transparent cursor-pointer pb-1 transition font-bold"
              :class="qaSort === 'trending' ? 'text-blue-600 border-b-2 border-blue-600' : 'hover:text-slate-900'"
              @click="qaSort = 'trending'"
            >
              THỊNH HÀNH
            </button>
            <button
              type="button"
              class="border-none bg-transparent cursor-pointer pb-1 transition font-bold"
              :class="qaSort === 'votes' ? 'text-blue-600 border-b-2 border-blue-600' : 'hover:text-slate-900'"
              @click="qaSort = 'votes'"
            >
              BÌNH CHỌN
            </button>
            <button
              type="button"
              class="border-none bg-transparent cursor-pointer pb-1 transition font-bold"
              :class="qaSort === 'rewards' ? 'text-blue-600 border-b-2 border-blue-600' : 'hover:text-slate-900'"
              @click="qaSort = 'rewards'"
            >
              PHẦN THƯỞNG
            </button>
          </div>
        </div>

        <div v-if="errorMessage" class="p-3 rounded bg-rose-50 border border-rose-200 text-rose-700 text-xs">
          {{ errorMessage }}
        </div>

        <!-- Questions Stream Cards -->
        <div class="space-y-4">
          <article
            v-for="q in displayedQuestions"
            :key="q.id"
            class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs flex gap-4 hover:border-blue-400 transition"
          >
            <!-- Left Vote Box (Chuẩn 09-qa-list.html) -->
            <div class="flex flex-col items-center justify-start min-w-[52px] border-r border-slate-100 pr-3 flex-shrink-0">
              <span class="text-2xl font-bold text-slate-800">{{ getScore(q) }}</span>
              <button
                type="button"
                class="text-[10px] font-bold text-slate-400 hover:text-blue-600 flex items-center gap-0.5 mt-0.5 uppercase border-none bg-transparent cursor-pointer p-0"
                @click="voteQuestion(q.id)"
              >
                ▲ VOTE
              </button>
            </div>

            <!-- Content Body -->
            <div class="flex-1 space-y-1.5 min-w-0">
              <div class="flex items-center justify-between text-xs">
                <div class="flex items-center gap-2 flex-wrap">
                  <img
                    :src="getAuthorAvatar(q)"
                    alt="Author"
                    class="w-5 h-5 rounded-full object-cover border border-slate-200"
                  >
                  <span class="font-bold text-slate-800">{{ getAuthorName(q) }}</span>
                  <span class="text-[11px] text-slate-500">⚪ 11</span>
                  <span class="text-[11px] text-amber-600 font-semibold">🟡 20</span>
                  <span class="text-slate-400">• Đặt câu hỏi lúc {{ getFormattedTime(q) }}</span>
                </div>
                <span
                  class="px-2 py-0.5 bg-emerald-50 text-emerald-700 font-bold rounded text-[11px] flex items-center gap-1 border border-emerald-200 flex-shrink-0"
                >
                  <span class="material-symbols-outlined text-xs">chat_bubble</span>
                  {{ getAnswerCount(q) }} câu trả lời
                </span>
              </div>

              <h2
                class="text-sm font-bold text-blue-600 hover:underline leading-snug cursor-pointer"
                @click="selectQuestion(q.id)"
              >
                {{ q.title }}
              </h2>

              <p class="text-xs text-slate-600 leading-relaxed line-clamp-2">
                {{ getBodySnippet(q) }}
              </p>

              <div class="flex items-center gap-2 pt-2 text-[11px] flex-wrap">
                <span class="px-2 py-0.5 bg-blue-50 text-blue-700 font-semibold rounded">
                  {{ getTopicName(q) }}
                </span>
                <span v-if="getCategoryName(q)" class="px-2 py-0.5 bg-blue-50 text-blue-700 font-semibold rounded">
                  {{ getCategoryName(q) }}
                </span>
                <span class="px-2 py-0.5 bg-emerald-50 text-emerald-700 font-bold rounded">
                  quychuan
                </span>
                <span class="text-slate-400 ml-auto">
                  {{ getAnswerCount(q) }} câu trả lời • 3 lượt xem
                </span>
              </div>

              <div
                v-if="getAnswerCount(q) === 0"
                class="pt-1 flex items-center gap-1.5 text-xs text-rose-600 font-medium"
              >
                <span class="material-symbols-outlined text-sm">error</span>
                <span>Chưa có câu trả lời được chấp nhận</span>
              </div>
            </div>
          </article>
        </div>
      </section>

      <!-- RIGHT SIDEBAR: KNOWLEDGE PROVENANCE & WIDGETS (ĐÁP ỨNG UNIT TEST LearningView.spec.ts) -->
      <aside class="md:col-span-3 space-y-4 text-xs">
        <!-- Provenance Block -->
        <div class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-3">
          <div class="flex items-center justify-between pb-2 border-b border-slate-100">
            <span class="font-bold text-slate-400 uppercase text-[10px] tracking-wider">KNOWLEDGE PROVENANCE</span>
            <span class="w-2 h-2 rounded-full bg-emerald-500"></span>
          </div>

          <div v-if="items.length > 0 && items[0]">
            <h3 class="font-bold text-slate-900 text-sm leading-snug">{{ items[0].title }}</h3>
            <p class="text-slate-500 text-[11px] mt-1">{{ items[0].summary || 'Tài liệu hướng dẫn bắt đầu với Graph RAG.' }}</p>
            
            <div class="space-y-1.5 pt-3 mt-3 border-t border-slate-100 font-mono text-[10px]">
              <div class="text-slate-500">
                <span class="font-bold text-slate-700">Source ID:</span>
                <span class="block truncate text-slate-600">{{ items[0].id }}</span>
              </div>
              <div class="text-slate-500">
                <span class="font-bold text-slate-700">Version ID:</span>
                <span class="block truncate text-slate-600">{{ items[0].current_version_id }}</span>
              </div>
            </div>

            <div class="p-2.5 rounded bg-amber-50 border border-amber-200 text-amber-800 text-[11px] leading-relaxed mt-3">
              Knowledge Graph sẽ chỉ tạo projection có provenance từ source/version này. AI chưa tự ghi dữ liệu vào graph.
            </div>
          </div>
          
          <div v-else class="text-slate-400 italic">
            Đang tải dữ liệu tri thức...
          </div>
        </div>

        <!-- Nhãn phổ biến (Chuẩn 09-qa-list.html) -->
        <div class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-2 text-xs">
          <h3 class="font-bold text-slate-900 text-xs">Nhãn phổ biến</h3>
          <div class="flex flex-wrap gap-2 pt-1">
            <span class="px-2.5 py-1 bg-emerald-50 text-emerald-700 font-bold rounded text-xs border border-emerald-200 cursor-pointer">
              quychuan <span class="text-emerald-500 font-normal">× 1</span>
            </span>
            <span class="px-2.5 py-1 bg-slate-100 text-slate-700 font-medium rounded text-xs hover:bg-slate-200 cursor-pointer">
              laravel <span class="text-slate-400 font-normal">× 8</span>
            </span>
            <span class="px-2.5 py-1 bg-slate-100 text-slate-700 font-medium rounded text-xs hover:bg-slate-200 cursor-pointer">
              microservices <span class="text-slate-400 font-normal">× 5</span>
            </span>
          </div>
        </div>

        <!-- Top Contributors -->
        <div class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-2">
          <h3 class="font-bold text-slate-900 text-xs">Chuyên gia tích cực</h3>
          <div class="flex items-center gap-2 p-1.5 rounded hover:bg-slate-50 cursor-pointer">
            <img src="https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=80" class="w-6 h-6 rounded-full object-cover">
            <div>
              <span class="font-bold text-slate-800 block leading-tight">Võ Thành Luân</span>
              <span class="text-[10px] text-slate-400">1,450 điểm</span>
            </div>
          </div>
          <div class="flex items-center gap-2 p-1.5 rounded hover:bg-slate-50 cursor-pointer">
            <img src="https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=80" class="w-6 h-6 rounded-full object-cover">
            <div>
              <span class="font-bold text-slate-800 block leading-tight">Phạm Phát</span>
              <span class="text-[10px] text-slate-400">1,120 điểm</span>
            </div>
          </div>
        </div>
      </aside>
    </main>

    <!-- TAB 2: TRI THỨC DOANH NGHIỆP (GỒM TÌM KIẾM TRI THỨC & SƠ ĐỒ KNOWLEDGE GRAPH) -->
    <main
      v-else-if="activeTab === 'knowledge' || activeTab === 'search' || activeTab === 'graph'"
      class="max-w-[1440px] mx-auto w-full px-4 lg:px-8 py-5 flex-1 flex flex-col gap-4 text-xs"
    >
      <!-- Sub-navigation inside Tri thức doanh nghiệp -->
      <div class="flex flex-wrap items-center justify-between gap-3 bg-white rounded-lg border border-slate-200 px-4 py-2.5 shadow-xs">
        <div class="flex items-center gap-2">
          <button
            type="button"
            class="flex items-center gap-1.5 px-3.5 py-1.5 rounded-md font-semibold cursor-pointer border-none transition"
            :class="enterpriseSubTab === 'search' ? 'bg-blue-600 text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200'"
            @click="switchEnterpriseSubTab('search')"
          >
            <span class="material-symbols-outlined text-sm">search</span>
            <span>Tìm kiếm tri thức &amp; tài liệu</span>
          </button>
          <button
            type="button"
            class="flex items-center gap-1.5 px-3.5 py-1.5 rounded-md font-semibold cursor-pointer border-none transition"
            :class="enterpriseSubTab === 'graph' ? 'bg-blue-600 text-white' : 'bg-slate-100 text-slate-700 hover:bg-slate-200'"
            @click="switchEnterpriseSubTab('graph')"
          >
            <span class="material-symbols-outlined text-sm">hub</span>
            <span>Sơ đồ Tri thức (Knowledge Graph)</span>
          </button>
        </div>
        <span class="text-[11px] text-slate-500">Tra cứu tài liệu công bố, hỏi đáp chuyên môn và liên kết tri thức nội bộ</span>
      </div>

      <!-- SUB-TAB: KNOWLEDGE GRAPH EXPLORER (READ-ONLY) -->
      <KnowledgeGraphExplorer
        v-if="enterpriseSubTab === 'graph'"
        :token="token"
        :documents="items"
        :questions="questions"
        :topics="topics"
        @open-document="docId => openRelatedSource('document', docId)"
        @open-question="qId => openRelatedSource('question', qId)"
      />

      <!-- SUB-TAB: TÌM KIẾM TRI THỨC & DANH SÁCH TÀI LIỆU -->
      <div v-else class="space-y-5">
        <div class="bg-white border border-slate-200 rounded-lg p-6 shadow-xs text-center space-y-3">
          <h1 class="text-xl font-bold text-slate-900">Tìm kiếm Tri thức &amp; Chuyên gia AI</h1>
          <p class="text-slate-500">Tìm theo nội dung, ý nghĩa và mối liên kết trong tài liệu đã công bố</p>
          <div class="relative max-w-xl mx-auto">
            <input
              v-model="searchInput"
              type="text"
              class="w-full pl-4 pr-24 py-2.5 bg-slate-50 border border-slate-200 rounded-lg text-xs outline-none focus:border-blue-500 focus:bg-white transition"
              placeholder="Nhập nội dung cần tra cứu..."
              @keyup.enter="runKnowledgeSearch"
            >
            <button
              type="button"
              class="absolute right-1 top-1 px-4 py-1.5 bg-blue-600 hover:bg-blue-700 text-white rounded-md font-bold text-xs border-none cursor-pointer disabled:opacity-50"
              :disabled="searchBusy"
              @click="runKnowledgeSearch"
            >
              {{ searchBusy ? 'Đang tìm...' : 'Tìm' }}
            </button>
          </div>
          <div v-if="topics.length" class="flex flex-wrap justify-center items-center gap-1.5 pt-1">
            <span class="text-[11px] text-slate-400">Chủ đề gợi ý:</span>
            <button
              v-for="topic in topics.slice(0, 5)"
              :key="topic.id"
              type="button"
              class="px-2.5 py-1 rounded-full bg-slate-100 hover:bg-blue-50 hover:text-blue-700 text-slate-600 text-[11px] font-medium border-none cursor-pointer transition"
              @click="searchInput = topic.name; runKnowledgeSearch()"
            >
              {{ topic.name }}
            </button>
          </div>
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
          <!-- LEFT SIDEBAR: TÀI LIỆU ĐÃ ĐỌC / ĐÃ TẢI GẦN ĐÂY -->
          <aside class="lg:col-span-4 space-y-4">
            <div class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-3">
              <div class="flex items-center justify-between pb-2 border-b border-slate-100">
                <h2 class="font-bold text-slate-900 text-xs flex items-center gap-1.5">
                  <span class="material-symbols-outlined text-base text-blue-600">history</span>
                  <span>Tài liệu đã đọc &amp; tải gần đây</span>
                </h2>
                <span class="text-[10px] text-slate-400">{{ recentDocs.length }} mục</span>
              </div>

              <div v-if="recentDocs.length" class="space-y-2">
                <div
                  v-for="entry in recentDocs"
                  :key="entry.id"
                  class="p-2.5 rounded-md border border-slate-100 bg-slate-50/70 hover:border-blue-300 hover:bg-blue-50/40 transition cursor-pointer space-y-1"
                  @click="openDocumentById(entry.id)"
                >
                  <div class="flex items-center justify-between gap-2">
                    <span
                      class="px-1.5 py-0.5 rounded text-[10px] font-bold"
                      :class="entry.action === 'downloaded' ? 'bg-emerald-100 text-emerald-700' : 'bg-blue-100 text-blue-700'"
                    >
                      {{ entry.action === 'downloaded' ? 'Đã tải' : 'Đã đọc' }}
                    </span>
                    <span class="text-[10px] text-slate-400">{{ formattedDate(entry.at) }}</span>
                  </div>
                  <div class="font-bold text-slate-800 line-clamp-1">{{ entry.title }}</div>
                  <div class="text-[11px] text-slate-500">{{ entry.topic_name }}</div>
                </div>
              </div>
              <div v-else class="text-[11px] text-slate-500 leading-relaxed py-2">
                Bạn chưa mở hoặc tải tài liệu nào trong phiên này. Chọn một tài liệu bên cạnh để đọc hoặc tải xuống.
              </div>
            </div>

            <div v-if="items.length" class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-2.5">
              <div class="flex items-center justify-between pb-2 border-b border-slate-100">
                <h2 class="font-bold text-slate-900 text-xs flex items-center gap-1.5">
                  <span class="material-symbols-outlined text-base text-emerald-600">menu_book</span>
                  <span>Tài liệu mới công bố</span>
                </h2>
                <button
                  type="button"
                  class="text-[11px] font-semibold text-blue-600 hover:underline border-none bg-transparent cursor-pointer p-0"
                  @click="selectTab('library')"
                >
                  Xem thư viện →
                </button>
              </div>
              <div class="space-y-1.5">
                <button
                  v-for="doc in items.slice(0, 5)"
                  :key="doc.id"
                  type="button"
                  class="w-full text-left p-2 rounded hover:bg-slate-50 border border-transparent hover:border-slate-200 bg-transparent cursor-pointer transition"
                  @click="openDocumentById(doc.id)"
                >
                  <div class="font-semibold text-slate-800 line-clamp-1">{{ doc.title }}</div>
                  <div class="text-[10px] text-slate-400 mt-0.5">{{ doc.topic_name }} • {{ formattedDate(doc.published_at) }}</div>
                </button>
              </div>
            </div>
          </aside>

          <!-- CENTER / MAIN: KẾT QUẢ TÌM KIẾM & DANH SÁCH TÀI LIỆU -->
          <section class="lg:col-span-8 space-y-4">
            <div v-if="searchMode || errorMessage" class="flex flex-wrap items-center justify-between gap-2">
              <p v-if="searchMode" class="text-slate-500">
                Chế độ: <strong>{{ searchMode === 'hybrid' ? 'Từ khóa + ngữ nghĩa' : 'Từ khóa' }}</strong>
                <span v-if="hasSearched"> • {{ searchResults.length }} kết quả cho “{{ lastSearchedQuery }}”</span>
              </p>
              <p v-if="errorMessage" class="text-rose-600 font-medium">{{ errorMessage }}</p>
            </div>

            <!-- Search results list -->
            <div v-if="hasSearched && searchResults.length" class="space-y-3">
              <article
                v-for="item in searchResults"
                :key="item.id"
                class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-2 hover:border-blue-400 transition"
              >
                <div class="flex justify-between items-center">
                  <span class="px-2 py-0.5 rounded text-[10px] font-bold" :class="item.typeColor">{{ item.type }}</span>
                  <span class="px-2 py-0.5 rounded bg-blue-50 text-blue-700 text-[10px] font-bold">{{ item.matchScore }}</span>
                </div>
                <h2
                  class="font-bold text-slate-900 text-sm hover:text-blue-600 cursor-pointer"
                  @click="openSearchResult(item)"
                >
                  {{ item.title }}
                </h2>
                <p class="text-slate-600">{{ item.snippet }}</p>
                <div class="pt-2 border-t border-slate-50 flex justify-between items-center text-[11px] text-slate-400">
                  <span>{{ item.relation }}</span>
                  <div class="flex items-center gap-3">
                    <button
                      v-if="item.sourceType === 'document'"
                      type="button"
                      class="text-slate-600 font-semibold hover:text-blue-600 border-none bg-transparent cursor-pointer"
                      @click="handleDownload(item.id)"
                    >
                      Tải xuống
                    </button>
                    <button
                      type="button"
                      class="text-blue-600 font-semibold hover:underline border-none bg-transparent cursor-pointer"
                      @click="openSearchResult(item)"
                    >
                      Mở chi tiết →
                    </button>
                  </div>
                </div>
              </article>
            </div>

            <!-- Empty search state + Fallback document list so center is never blank -->
            <div v-else class="space-y-4">
              <div
                v-if="hasSearched && !searchBusy"
                class="bg-amber-50 border border-amber-200 rounded-lg p-4 text-amber-900 flex items-center justify-between gap-3"
              >
                <div>
                  <div class="font-bold">Không tìm thấy kết quả khớp trực tiếp với “{{ lastSearchedQuery }}”</div>
                  <div class="text-[11px] text-amber-800 mt-0.5">Dưới đây là danh sách các tài liệu tri thức hiện có để bạn tham khảo nhanh.</div>
                </div>
                <button
                  type="button"
                  class="px-3 py-1.5 rounded bg-white border border-amber-300 text-amber-900 font-semibold cursor-pointer flex-shrink-0"
                  @click="hasSearched = false; searchResults = []; searchInput = ''; searchMode = ''"
                >
                  Xóa lọc
                </button>
              </div>

              <div class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-3">
                <div class="flex items-center justify-between pb-2 border-b border-slate-100">
                  <h2 class="font-bold text-slate-900 text-sm">Danh sách tài liệu tri thức doanh nghiệp</h2>
                  <span class="text-[11px] text-slate-500">{{ items.length }} tài liệu</span>
                </div>

                <div v-if="items.length" class="divide-y divide-slate-100">
                  <article
                    v-for="doc in items"
                    :key="doc.id"
                    class="py-3 first:pt-1 last:pb-1 flex flex-col sm:flex-row sm:items-center justify-between gap-3"
                  >
                    <div class="space-y-1 min-w-0">
                      <div class="flex items-center gap-2 flex-wrap">
                        <span class="px-2 py-0.5 rounded bg-blue-50 text-blue-700 text-[10px] font-bold">{{ doc.topic_name }}</span>
                        <span v-if="doc.category_name" class="px-2 py-0.5 rounded bg-slate-100 text-slate-600 text-[10px] font-semibold">{{ doc.category_name }}</span>
                        <span class="text-[10px] text-slate-400">{{ formattedDate(doc.published_at) }}</span>
                      </div>
                      <h3
                        class="font-bold text-slate-900 text-sm hover:text-blue-600 cursor-pointer truncate"
                        @click="openDocumentById(doc.id)"
                      >
                        {{ doc.title }}
                      </h3>
                      <p class="text-slate-600 line-clamp-2">{{ doc.summary || 'Tài liệu hướng dẫn và quy chuẩn tri thức nội bộ.' }}</p>
                    </div>
                    <div class="flex items-center gap-2 flex-shrink-0">
                      <button
                        type="button"
                        class="px-3 py-1.5 rounded bg-slate-100 hover:bg-slate-200 text-slate-700 font-semibold border-none cursor-pointer"
                        @click="openDocumentById(doc.id)"
                      >
                        Xem chi tiết
                      </button>
                      <button
                        type="button"
                        class="px-3 py-1.5 rounded bg-blue-50 hover:bg-blue-100 text-blue-700 font-semibold border-none cursor-pointer"
                        @click="handleDownload(doc.id)"
                      >
                        Tải xuống
                      </button>
                    </div>
                  </article>
                </div>
                <div v-else class="py-8 text-center text-slate-400">
                  Chưa có tài liệu nào được công bố.
                </div>
              </div>
            </div>
          </section>
        </div>
      </div>
    </main>

    <!-- TAB 3: THƯ VIỆN TÀI LIỆU & PHÒNG BAN (08-learning-home.html) -->
    <main
      v-else-if="activeTab === 'library'"
      class="max-w-[1440px] mx-auto px-4 lg:px-8 py-6 flex-1 w-full grid grid-cols-1 md:grid-cols-12 gap-6"
    >
      <aside class="md:col-span-3 space-y-4 text-xs">
        <div class="bg-white rounded-lg border border-slate-200 p-3 shadow-xs space-y-1">
          <span class="font-bold text-slate-400 uppercase text-[10px] tracking-wider px-2 block mb-1">PHÒNG BAN &amp; CHỦ ĐỀ</span>
          <button
            type="button"
            class="w-full flex items-center justify-between p-2 rounded transition cursor-pointer border-none text-left"
            :class="libraryCategory === 'ALL' ? 'bg-blue-50 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="libraryCategory = 'ALL'"
          >
            <span>Tất cả tài liệu</span>
            <span class="text-slate-400 font-mono">{{ items.length }}</span>
          </button>
          <button
            v-for="topic in topics"
            :key="topic.id"
            type="button"
            class="w-full flex items-center justify-between p-2 rounded transition cursor-pointer border-none text-left"
            :class="libraryCategory === topic.id ? 'bg-blue-50 text-blue-700 font-bold' : 'hover:bg-slate-50 text-slate-700 bg-transparent'"
            @click="libraryCategory = topic.id"
          >
            <span class="truncate">{{ topic.name }}</span>
            <span class="text-slate-400 font-mono">{{ items.filter(i => i.topic_id === topic.id).length }}</span>
          </button>
        </div>
      </aside>

      <section class="md:col-span-9 space-y-4 text-xs">
        <div class="flex items-center justify-between pb-2 border-b border-slate-200">
          <div>
            <h1 class="text-base font-bold text-slate-900 leading-tight">Thư viện tài liệu học tập &amp; Tri thức</h1>
            <p class="text-xs text-slate-500 mt-0.5">Tổng hợp tài liệu theo phòng ban, chủ đề đã xuất bản và bạn có quyền truy cập</p>
          </div>
          <span class="text-xs text-slate-500">{{ libraryDocs.length }} tài liệu</span>
        </div>

        <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
          <div
            v-for="doc in libraryDocs"
            :key="doc.id"
            class="bg-white rounded-lg border border-slate-200 p-4 shadow-xs space-y-3 flex flex-col justify-between hover:border-blue-400 transition"
          >
            <div class="space-y-2">
              <div class="flex items-center justify-between">
                <span
                  class="px-2 py-0.5 rounded text-[10px] font-bold uppercase tracking-wider"
                  :class="doc.type === 'PDF' ? 'bg-rose-100 text-rose-700' : doc.type === 'DOCX' ? 'bg-blue-100 text-blue-700' : 'bg-emerald-100 text-emerald-700'"
                >
                  {{ doc.type }}
                </span>
                <span v-if="doc.isIndexed" class="px-2 py-0.5 rounded bg-emerald-50 text-emerald-700 text-[10px] font-semibold flex items-center gap-1">
                  <span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span>
                  Đã chỉ mục AI
                </span>
              </div>
              <h2
                class="font-bold text-slate-900 text-sm leading-snug hover:text-blue-600 cursor-pointer"
                @click="openDocumentById(doc.id)"
              >
                {{ doc.title }}
              </h2>
              <p v-if="doc.summary" class="text-[11px] text-slate-600 line-clamp-2">{{ doc.summary }}</p>
              <div class="text-[11px] text-slate-500">Chủ đề / Phòng ban: <strong>{{ doc.author }}</strong> • {{ doc.date }}</div>
            </div>

            <div class="pt-3 border-t border-slate-100 flex items-center justify-between text-slate-500">
              <button
                type="button"
                class="text-xs font-semibold text-slate-700 hover:text-blue-600 bg-transparent border-none cursor-pointer p-0"
                @click="openDocumentById(doc.id)"
              >
                Xem chi tiết →
              </button>
              <button
                type="button"
                class="px-3 py-1.5 rounded bg-blue-50 hover:bg-blue-100 text-blue-700 font-semibold cursor-pointer border-none"
                @click="handleDownload(doc.id)"
              >
                Tải xuống
              </button>
            </div>
          </div>
        </div>
      </section>
    </main>

    <!-- TAB 5: BẢNG XẾP HẠNG BASE REWARD (12-leaderboard.html) -->
    <main
      v-else-if="activeTab === 'reward'"
      class="max-w-[1440px] mx-auto px-4 lg:px-8 py-8 flex-1 w-full space-y-8 text-xs"
    >
      <div class="bg-white rounded-lg border border-slate-200 p-8 shadow-xs text-center">
        <h1 class="text-xl font-bold text-slate-900">Vinh danh Đóng góp Tri thức &amp; Base Reward</h1>
        <p class="text-slate-500 mt-1">Ghi nhận các thành viên tích cực chia sẻ tài liệu và giải đáp câu hỏi chuyên môn</p>

        <div class="flex flex-wrap items-end justify-center gap-8 pt-6 pb-2">
          <!-- Rank 2 -->
          <div class="flex flex-col items-center">
            <div class="w-18 h-18 rounded-full border-3 border-slate-300 overflow-hidden shadow-sm">
              <img :src="leaderboard[1]?.avatar" class="w-full h-full object-cover">
            </div>
            <span class="text-xs font-bold mt-1.5">{{ leaderboard[1]?.name }}</span>
            <span class="text-[11px] text-blue-600 font-bold">🥈 {{ leaderboard[1]?.points }}</span>
          </div>

          <!-- Rank 1: Quán quân -->
          <div class="flex flex-col items-center -mt-4">
            <div class="w-24 h-24 rounded-full border-4 border-amber-400 ring-4 ring-amber-100 overflow-hidden shadow-md">
              <img :src="leaderboard[0]?.avatar" class="w-full h-full object-cover">
            </div>
            <span class="text-sm font-extrabold mt-1.5">{{ leaderboard[0]?.name }}</span>
            <span class="text-xs text-amber-600 font-black">👑 {{ leaderboard[0]?.points }}</span>
          </div>

          <!-- Rank 3 -->
          <div class="flex flex-col items-center">
            <div class="w-18 h-18 rounded-full border-2 border-amber-600 overflow-hidden shadow-sm">
              <img :src="leaderboard[2]?.avatar" class="w-full h-full object-cover">
            </div>
            <span class="text-xs font-bold mt-1.5">{{ leaderboard[2]?.name }}</span>
            <span class="text-[11px] text-amber-700 font-bold">🥉 {{ leaderboard[2]?.points }}</span>
          </div>
        </div>
      </div>

      <div class="bg-white rounded-lg border border-slate-200 overflow-hidden shadow-xs">
        <table class="w-full text-left">
          <thead class="bg-slate-50 text-[11px] font-bold text-slate-500 uppercase border-b border-slate-200">
            <tr>
              <th class="px-4 py-3 text-center w-16">Hạng</th>
              <th class="px-4 py-3">Thành viên</th>
              <th class="px-4 py-3">Chức vụ</th>
              <th class="px-4 py-3">Danh hiệu</th>
              <th class="px-4 py-3 text-right">Tổng điểm</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-slate-100">
            <tr v-for="item in leaderboard" :key="item.rank" class="hover:bg-slate-50">
              <td class="px-4 py-3 text-center font-bold">#{{ item.rank }}</td>
              <td class="px-4 py-3 font-bold text-slate-900 flex items-center gap-2">
                <img :src="item.avatar" class="w-6 h-6 rounded-full object-cover">
                <span>{{ item.name }}</span>
              </td>
              <td class="px-4 py-3 text-slate-600">{{ item.role }}</td>
              <td class="px-4 py-3"><span class="px-2 py-0.5 rounded bg-blue-50 text-blue-700 font-semibold">{{ item.badge }}</span></td>
              <td class="px-4 py-3 text-right font-extrabold text-blue-700">{{ item.points }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </main>

    <!-- TAB 6: HỒ SƠ CÁ NHÂN (06-profile.html) -->
    <main
      v-else-if="activeTab === 'profile'"
      class="max-w-4xl mx-auto px-4 lg:px-8 py-8 flex-1 w-full space-y-6 text-xs"
    >
      <div class="bg-white rounded-lg border border-slate-200 p-6 shadow-xs space-y-4">
        <div class="flex items-center gap-4 pb-4 border-b border-slate-100">
          <img
            src="https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=120"
            class="w-16 h-16 rounded-full object-cover border-2 border-slate-200"
          >
          <div>
            <h1 class="text-lg font-bold text-slate-900">{{ props.user?.display_name || 'Sang Phạm' }}</h1>
            <p class="text-slate-500">{{ props.user?.email || 'sang.pham@openhello.vn' }}</p>
            <span class="mt-2 inline-block px-2.5 py-0.5 rounded-full bg-blue-50 text-blue-700 font-bold text-[10px]">
              Tài khoản doanh nghiệp Openhello
            </span>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-4">
          <div class="p-3 bg-slate-50 rounded border border-slate-100">
            <span class="text-slate-400 block text-[10px]">Mã User ID</span>
            <span class="font-bold font-mono">{{ props.user?.id || 'user-sangpt' }}</span>
          </div>
          <div class="p-3 bg-slate-50 rounded border border-slate-100">
            <span class="text-slate-400 block text-[10px]">Đơn vị Tổ chức</span>
            <span class="font-bold font-mono">{{ props.user?.organization_id || 'org-Openhello.vn' }}</span>
          </div>
        </div>

        <div class="pt-3 border-t border-slate-100 flex items-center justify-between">
          <span>Bảo mật: Mật khẩu &amp; 2FA đã thiết lập an toàn</span>
          <button
            type="button"
            class="px-3 py-1.5 rounded bg-blue-600 hover:bg-blue-700 text-white font-semibold cursor-pointer border-none"
            @click="showAlert('Gửi OTP đổi mật khẩu về email của bạn.')"
          >
            Đổi mật khẩu
          </button>
        </div>
      </div>
    </main>

    <!-- TAB 7: QUẢN TRỊ TÙY CHỈNH (07-admin-social.html) -->
    <main
      v-else-if="activeTab === 'admin'"
      class="max-w-[1440px] mx-auto px-4 lg:px-8 py-6 flex-1 w-full space-y-6 text-xs"
    >
      <div class="flex justify-between items-center pb-2 border-b border-slate-200">
        <div>
          <h1 class="text-xl font-bold text-slate-900">Hàng đợi kiểm duyệt nội dung Inside &amp; Square</h1>
          <p class="text-slate-500 mt-0.5">Giám sát bài viết, câu hỏi Q&amp;A và tài liệu được gắn cờ tự động</p>
        </div>
        <button
          type="button"
          class="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white font-bold rounded-md shadow-xs border-none cursor-pointer"
          @click="showAlert('Đang trích xuất báo cáo kiểm duyệt tuần!')"
        >
          Xuất báo cáo
        </button>
      </div>

      <div class="grid grid-cols-4 gap-4">
        <div class="bg-white p-4 rounded-lg border border-slate-200 shadow-xs"><span class="text-slate-500 block">Chờ kiểm duyệt</span><span class="text-2xl font-black text-amber-500">3</span></div>
        <div class="bg-white p-4 rounded-lg border border-slate-200 shadow-xs"><span class="text-slate-500 block">Đã duyệt tuần</span><span class="text-2xl font-black text-emerald-600">128</span></div>
        <div class="bg-white p-4 rounded-lg border border-slate-200 shadow-xs"><span class="text-slate-500 block">Gắn cờ vi phạm</span><span class="text-2xl font-black text-rose-500">0</span></div>
        <div class="bg-white p-4 rounded-lg border border-slate-200 shadow-xs"><span class="text-slate-500 block">Tổng nội dung</span><span class="text-2xl font-black text-blue-600">450</span></div>
      </div>
    </main>

  </div>
</template>

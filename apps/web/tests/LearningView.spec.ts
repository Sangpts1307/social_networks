import { flushPromises, mount } from '@vue/test-utils'
import { describe, expect, it, vi, beforeEach } from 'vitest'
import LearningView from '../src/views/LearningView.vue'
import { learningApi } from '../src/api/learning'
import { searchKnowledge } from '../src/api/ai'

vi.mock('../src/api/learning', () => ({
  learningApi: {
    topics: vi.fn(),
    items: vi.fn(),
    questions: vi.fn(),
    courses: vi.fn().mockResolvedValue({ data: [] }),
    leaderboard: vi.fn(),
    item: vi.fn(),
    documentDownload: vi.fn(),
  },
}))

vi.mock('../src/api/ai', () => ({
  searchKnowledge: vi.fn(),
  relatedKnowledge: vi.fn().mockResolvedValue({ data: [] }),
  fetchSourceGraph: vi.fn().mockResolvedValue({ data: { source: { type: 'document', id: '' }, nodes: [], edges: [], concepts: [] } }),
  fetchApprovedGraph: vi.fn().mockResolvedValue({ data: { concepts: [], relations: [] } }),
}))

vi.mock('../src/api/social', () => ({
  socialApi: {
    directoryUsers: vi.fn().mockResolvedValue({ data: [] }),
  },
}))

const mockedLearningApi = vi.mocked(learningApi)
const mockedSearchKnowledge = vi.mocked(searchKnowledge)

describe('LearningView', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    window.localStorage.clear()
    mockedLearningApi.topics.mockResolvedValue({
      data: [{
        id: '70000000-0000-4000-8000-000000000001',
        code: 'engineering',
        name: 'Kỹ thuật',
        description: 'Tri thức kỹ thuật nội bộ',
        categories: [],
      }],
    })
    mockedLearningApi.items.mockResolvedValue({
      data: [{
        id: '70000000-0000-4000-8000-000000000005',
        topic_id: '70000000-0000-4000-8000-000000000001',
        category_id: null,
        title: 'Khởi đầu với Knowledge Graph',
        summary: 'Tài liệu demo.',
        published_at: '2026-09-19T00:00:00Z',
        current_version_id: '70000000-0000-4000-8000-000000000006',
        published_version_id: '70000000-0000-4000-8000-000000000006',
        topic_name: 'Kỹ thuật',
        category_name: null,
      }],
    })
    mockedLearningApi.questions.mockResolvedValue({ data: [], meta: { next_cursor: null } })
    mockedLearningApi.leaderboard.mockResolvedValue({ data: [] })
  })

  it('renders published Knowledge Items and their graph provenance', async () => {
    const wrapper = mount(LearningView, { props: { token: 'a'.repeat(64) } })
    await flushPromises()

    expect(mockedLearningApi.topics).toHaveBeenCalledWith('a'.repeat(64))
    expect(mockedLearningApi.items).toHaveBeenCalledWith('a'.repeat(64), undefined)
    expect(wrapper.text()).toContain('Khởi đầu với Knowledge Graph')
    expect(wrapper.text()).toContain('Source ID')
    expect(wrapper.text()).toContain('AI chưa tự ghi dữ liệu vào graph')
  })

  it('renders only 3 main tabs in navbar and emits back on Openhello click', async () => {
    const wrapper = mount(LearningView, { props: { token: 'a'.repeat(64) } })
    await flushPromises()

    const navText = wrapper.find('header nav').text()
    expect(navText).toContain('Câu hỏi')
    expect(navText).toContain('Tri thức doanh nghiệp')
    expect(navText).toContain('Thư viện')
    expect(navText).not.toContain('Bảng xếp hạng')
    expect(navText).not.toContain('Tùy chỉnh')

    await wrapper.find('button[title="Quay lại cổng Portal"]').trigger('click')
    expect(wrapper.emitted('back')).toBeTruthy()
  })

  it('shows recent documents sidebar and document list on search screen even when search returns 0 results', async () => {
    mockedSearchKnowledge.mockResolvedValue({
      data: { ranked_sources: [], documents: [], questions: [] },
      meta: { mode: 'hybrid' },
    })

    const wrapper = mount(LearningView, {
      props: { token: 'a'.repeat(64), initialTab: 'search' },
    })
    await flushPromises()

    expect(wrapper.text()).toContain('Tài liệu đã đọc & tải gần đây')
    expect(wrapper.text()).toContain('Danh sách tài liệu tri thức doanh nghiệp')
    expect(wrapper.text()).toContain('Khởi đầu với Knowledge Graph')

    const input = wrapper.find('input[placeholder="Nhập nội dung cần tra cứu..."]')
    await input.setValue('Tối ưu database')
    await input.trigger('keyup.enter')
    await flushPromises()

    expect(wrapper.text()).toContain('Không tìm thấy kết quả khớp trực tiếp với “Tối ưu database”')
    expect(wrapper.text()).toContain('Khởi đầu với Knowledge Graph')
  })

  it('opens search tab first when clicking Tri thức doanh nghiệp and renders read-only Knowledge Graph when switching to graph sub-tab', async () => {
    const wrapper = mount(LearningView, { props: { token: 'a'.repeat(64) } })
    await flushPromises()

    const knowledgeNavBtn = wrapper.findAll('header nav button').find(btn => btn.text().includes('Tri thức doanh nghiệp'))
    expect(knowledgeNavBtn).toBeDefined()
    await knowledgeNavBtn!.trigger('click')
    await flushPromises()

    expect(wrapper.text()).toContain('Tìm kiếm Tri thức & Chuyên gia AI')
    expect(wrapper.text()).not.toContain('Mạng tri thức liên kết')

    const graphSubTabBtn = wrapper.findAll('button').find(btn => btn.text().includes('Sơ đồ Tri thức (Knowledge Graph)'))
    expect(graphSubTabBtn).toBeDefined()
    await graphSubTabBtn!.trigger('click')
    await flushPromises()

    expect(wrapper.text()).toContain('Mạng tri thức liên kết')
    expect(wrapper.text()).toContain('Chọn một nút trên sơ đồ để xem nội dung và thông tin liên quan.')
    expect(wrapper.find('button[aria-label="Mở bộ lọc"]').exists()).toBe(true)
    expect(wrapper.text()).not.toContain('Xóa')
  })
})

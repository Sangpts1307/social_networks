<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Ramsey\Uuid\Uuid;

class KnowledgeLearningContentSeeder extends Seeder
{
    public function run(): void
    {
        $organizationId = '10000000-0000-4000-8000-000000000001';
        $expertId = '30000000-0000-4000-8000-000000000002';
        $memberId = '30000000-0000-4000-8000-000000000003';
        $documents = DB::table('documents')->join('knowledge_topics', 'knowledge_topics.id', '=', 'documents.topic_id')
            ->where('documents.organization_id', $organizationId)->where('documents.title', 'like', 'KB-%')
            ->whereNull('documents.deleted_at')
            ->select('documents.id', 'documents.title', 'documents.topic_id', 'knowledge_topics.name as topic_name')
            ->orderBy('documents.title')->get()->groupBy('topic_id');

        foreach ($documents as $topicId => $items) {
            if ($items->count() < 2) continue;
            $categoryId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.learning.category.'.$topicId)->toString();
            DB::table('knowledge_categories')->updateOrInsert(['id' => $categoryId], [
                'organization_id' => $organizationId, 'topic_id' => $topicId, 'code' => 'reference',
                'name' => 'Tài liệu tham khảo', 'status' => 'active', 'sort_order' => 1,
                'created_at' => now(), 'updated_at' => now(),
            ]);

            $courseId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.learning.course.'.$topicId)->toString();
            DB::table('courses')->updateOrInsert(['id' => $courseId], [
                'organization_id' => $organizationId, 'topic_id' => $topicId, 'owner_user_id' => $expertId,
                'title' => 'Lộ trình tìm hiểu '.$items->first()->topic_name,
                'description_markdown' => 'Lộ trình tham khảo các tài liệu hiện có trong kho tri thức về '.$items->first()->topic_name.'.',
                'status' => 'published', 'visibility' => 'organization', 'published_at' => now(),
                'created_at' => now(), 'updated_at' => now(),
            ]);
            $moduleId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.learning.module.'.$topicId)->toString();
            DB::table('course_modules')->updateOrInsert(['id' => $moduleId], [
                'course_id' => $courseId, 'title' => 'Tài liệu nền tảng',
                'description' => 'Đọc tài liệu gốc trong kho tri thức.', 'sort_order' => 1,
                'created_at' => now(), 'updated_at' => now(),
            ]);

            foreach ($items->take(4)->values() as $index => $document) {
                [$code, $title] = array_pad(explode(' · ', $document->title, 2), 2, $document->title);
                $lessonId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.learning.lesson.'.$document->id)->toString();
                DB::table('lessons')->updateOrInsert(['id' => $lessonId], [
                    'course_module_id' => $moduleId, 'lesson_type' => 'document', 'title' => $title,
                    'content_markdown' => 'Đọc tài liệu '.$code.' trong kho tri thức.', 'document_id' => $document->id,
                    'video_object_key' => null, 'duration_seconds' => null, 'sort_order' => $index + 1,
                    'status' => 'published', 'created_at' => now(), 'updated_at' => now(),
                ]);
                if ($index >= 3) continue;
                $questionId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.learning.question.'.$document->id)->toString();
                $answerId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.learning.answer.'.$document->id)->toString();
                $questionTitle = 'Tìm hiểu '.$title.' ở tài liệu nào?';
                $questionBody = 'Tôi muốn tìm tài liệu chính thức về '.$title.' để tham khảo trong công việc.';
                $answerBody = 'Tài liệu phù hợp là '.$code.' · '.$title.'. Hãy mở tệp gốc trong kho tài liệu tri thức để xem nội dung và phiên bản hiện hành.';
                DB::table('questions')->updateOrInsert(['id' => $questionId], [
                    'organization_id' => $organizationId, 'topic_id' => $topicId, 'category_id' => $categoryId,
                    'author_user_id' => $memberId, 'title' => $questionTitle,
                    'body_markdown' => $questionBody, 'body_plaintext' => $questionBody,
                    'question_status' => 'resolved', 'visibility' => 'organization',
                    'accepted_answer_id' => $answerId, 'resolved_at' => now(), 'closed_at' => null,
                    'closed_by_user_id' => null, 'view_count' => 0, 'answer_count' => 1,
                    'created_at' => now(), 'updated_at' => now(),
                ]);
                DB::table('answers')->updateOrInsert(['id' => $answerId], [
                    'organization_id' => $organizationId, 'question_id' => $questionId, 'author_user_id' => $expertId,
                    'body_markdown' => $answerBody, 'body_plaintext' => $answerBody,
                    'answer_status' => 'published', 'is_accepted' => true, 'accepted_at' => now(),
                    'accepted_by_user_id' => $memberId, 'edited_at' => null,
                    'created_at' => now(), 'updated_at' => now(),
                ]);
            }
        }
    }
}

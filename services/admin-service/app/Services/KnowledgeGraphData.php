<?php

namespace App\Services;

class KnowledgeGraphData
{
    public function build(string $token): array
    {
        $learning = app(LearningGatewayClient::class);
        $identity = app(IdentityGatewayClient::class);
        $nodes = []; $edges = [];
        $add = function (string $type, string $id, string $name, array $detail = []) use (&$nodes): string {
            $key = $type.':'.$id;
            $nodes[$key] = ['id' => $key, 'type' => $type, 'name' => $name] + $detail;
            return $key;
        };
        $link = function (?string $from, ?string $to, string $relation, array $extra = []) use (&$edges, &$nodes): void {
            if ($from && $to && isset($nodes[$from], $nodes[$to])) $edges[$from.'|'.$to.'|'.$relation] = ['source' => $from, 'target' => $to, 'relation' => $relation] + $extra;
        };
        $users = [];
        for ($page = 1; $page <= 20; $page++) {
            $response = $identity->get('users?per_page=100&page='.$page, $token);
            if ($response === null) break;
            foreach ($response['data'] ?? [] as $user) $users[$user['id']] = $user;
            if ($page >= ($response['meta']['last_page'] ?? 1)) break;
        }
        $units = $identity->get('org-units', $token)['data'] ?? [];
        foreach ($units as $unit) $add('department', $unit['id'], $unit['name'], ['code' => $unit['code'] ?? null]);
        foreach ($users as $user) {
            $id = $add('person', $user['id'], $user['display_name'] ?: $user['email'], ['code' => $user['employee_code'] ?? null, 'email' => $user['email'] ?? null]);
            $link($id, isset($user['primary_org_unit_id']) ? 'department:'.$user['primary_org_unit_id'] : null, 'THUỘC_PHÒNG');
        }
        $docs = [];
        for ($page = 1; $page <= 100; $page++) {
            $response = $learning->get('documents?page='.$page, $token);
            if ($response === null) break;
            foreach ($response['data'] ?? [] as $doc) $docs[] = $doc;
            if (empty($response['meta']['next_page'])) break;
        }
        foreach ($docs as $doc) {
            $code = preg_match('/^(KB-[A-Z]+-\d+) · /u', $doc['title'] ?? '', $match) ? $match[1] : null;
            $id = $add('document', $doc['id'], $doc['title'], ['code' => $code, 'summary' => $doc['summary'] ?? null, 'created_at' => $doc['created_at'] ?? null, 'file_status' => $doc['current_file_scan_status'] ?? null, 'file_name' => $doc['current_filename'] ?? null, 'managed_document_id' => ($doc['current_file_scan_status'] ?? '') === 'clean' ? $doc['id'] : null, 'status' => $doc['document_status'] ?? null]);
            $link($id, isset($doc['org_unit_id']) ? 'department:'.$doc['org_unit_id'] : null, 'THUỘC_PHÒNG');
            $link($id, isset($doc['owner_user_id']) ? 'person:'.$doc['owner_user_id'] : null, 'DO_NGƯỜI_TẠO');
            if (!empty($doc['topic_id'])) {
                $topic = $add('topic', $doc['topic_id'], $doc['topic_name'] ?? 'Chủ đề');
                $link($id, $topic, 'THUỘC_CHỦ_ĐỀ');
            }
        }
        $ai = app(AiGatewayClient::class);
        foreach ($docs as $doc) {
            if (($doc['document_status'] ?? null) !== 'published') continue;
            $concepts = $ai->send('GET', 'curation/concepts?source_type=document&source_id='.$doc['id'], $token)['data'] ?? [];
            foreach ($concepts as $concept) {
                $conceptId = $add('concept', mb_strtolower(trim($concept['name'])), $concept['name'],
                    ['content' => $concept['description'] ?? null, 'evidence' => $concept['evidence'] ?? null]);
                $link('document:'.$doc['id'], $conceptId, 'NHẮC_ĐẾN');
            }
            $relations = $ai->send('GET', 'curation/relations?source_type=document&source_id='.$doc['id'], $token)['data'] ?? [];
            foreach ($relations as $relation) {
                $from = 'concept:'.mb_strtolower(trim($relation['from']));
                $to = 'concept:'.mb_strtolower(trim($relation['to']));
                $link($from, $to, $relation['type']);
            }
        }
        $questions = $learning->get('questions', $token)['data'] ?? [];
        foreach ($questions as $question) {
            $id = $add('question', $question['id'], $question['title'], ['content' => $question['body_plaintext'] ?? null, 'created_at' => $question['created_at'] ?? null, 'status' => $question['question_status'] ?? null, 'detail_url' => '/admin/knowledge-graph-demo?node=question:'.$question['id']]);
            $link($id, isset($question['author_user_id']) ? 'person:'.$question['author_user_id'] : null, 'ĐƯỢC_HỎI_BỞI');
            if (!empty($question['topic_id'])) {
                $topic = $add('topic', $question['topic_id'], $question['topic_name'] ?? 'Chủ đề');
                $link($id, $topic, 'THUỘC_CHỦ_ĐỀ');
            }
            foreach ($question['answers'] ?? [] as $answer) {
                $answerId = $add('answer', $answer['id'], mb_strimwidth($answer['body_plaintext'] ?? 'Câu trả lời', 0, 70, '…'), ['content' => $answer['body_plaintext'] ?? null, 'created_at' => $answer['created_at'] ?? null, 'status' => $answer['answer_status'] ?? null, 'detail_url' => '/admin/knowledge-graph-demo?node=answer:'.$answer['id']]);
                $link($answerId, $id, 'TRẢ_LỜI');
                $link($answerId, isset($answer['author_user_id']) ? 'person:'.$answer['author_user_id'] : null, 'DO_NGƯỜI_TẠO');
                if (preg_match('/\b(KB-[A-Z]+-\d+)\b/u', $answer['body_plaintext'] ?? '', $reference)) {
                    foreach ($docs as $document) {
                        if (str_starts_with($document['title'] ?? '', $reference[1].' · ')) {
                            $link($answerId, 'document:'.$document['id'], 'THAM_CHIẾU');
                            break;
                        }
                    }
                }
            }
        }
        foreach ($learning->get('courses', $token)['data'] ?? [] as $course) {
            $id = $add('course', $course['id'], $course['title'], ['content' => $course['description_markdown'] ?? null, 'created_at' => $course['created_at'] ?? null, 'status' => $course['status'] ?? null, 'detail_url' => '/admin/courses']);
            $link($id, isset($course['owner_user_id']) ? 'person:'.$course['owner_user_id'] : null, 'DO_NGƯỜI_TẠO');
            if (!empty($course['topic_id'])) {
                $topic = $add('topic', $course['topic_id'], $course['topic_name'] ?? 'Chủ đề');
                $link($id, $topic, 'THUỘC_CHỦ_ĐỀ');
            }
        }
        $curated = app(AiGatewayClient::class)->send('GET', 'curation/graph/approved', $token)['data'] ?? [];
        foreach ($curated['concepts'] ?? [] as $concept) {
            $sourceKey = ($concept['source_type'] ?? '').':'.($concept['source_id'] ?? '');
            if (! isset($nodes[$sourceKey]) || empty($concept['id']) || empty($concept['name'])) continue;
            $conceptKey = $add('concept', $concept['id'], $concept['name'], ['summary' => $concept['description'] ?? null]);
            $link($sourceKey, $conceptKey, 'CÓ_KHÁI_NIỆM', array_filter(['evidence' => $concept['evidence'] ?? null]));
        }
        foreach ($curated['relations'] ?? [] as $rel) {
            if (empty($rel['from_id']) || empty($rel['to_id']) || empty($rel['type'])) continue;
            $link('concept:'.$rel['from_id'], 'concept:'.$rel['to_id'], $rel['type'], array_filter(['evidence' => $rel['evidence'] ?? null]));
        }
        $relevant = [];
        foreach ($nodes as $node) if (in_array($node['type'], ['document', 'question', 'answer', 'course'], true)) $relevant[$node['id']] = true;
        foreach ($edges as $edge) if (isset($relevant[$edge['source']])) $relevant[$edge['target']] = true;
        foreach ($edges as $edge) if (str_starts_with($edge['source'], 'person:') && isset($relevant[$edge['source']]) && str_starts_with($edge['target'], 'department:')) $relevant[$edge['target']] = true;
        $nodes = array_filter($nodes, fn (array $node) => isset($relevant[$node['id']]));
        $edges = array_filter($edges, fn (array $edge) => isset($relevant[$edge['source']], $relevant[$edge['target']]));
        return ['nodes' => array_values($nodes), 'edges' => array_values($edges), 'source' => 'database'];
    }
}

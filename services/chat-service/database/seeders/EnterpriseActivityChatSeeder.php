<?php

namespace Database\Seeders;

use App\Models\ChatReadModel;
use App\Models\Conversation;
use App\Models\ConversationMember;
use App\Models\Message;
use Illuminate\Database\Seeder;

class EnterpriseActivityChatSeeder extends Seeder
{
    public function run(): void
    {
        $org = '10000000-0000-4000-8000-000000000001';
        $names = ['Nguyễn Minh Châu','Trần Gia Huy','Lê Ngọc Hà','Phạm Quốc Bảo','Võ Thanh Tâm','Đặng Thu Trang','Bùi Đức Anh','Hoàng Hải Yến','Đỗ Khánh Linh','Ngô Tuấn Kiệt','Mai Phương Thảo','Lý Minh Khang','Phan Nhật Anh','Dương Quỳnh Mai','Tạ Hoàng Long','Cao Mỹ Duyên','Hồ Quốc Việt','Vũ Bảo Ngọc','Trịnh Anh Tú','Đinh Thảo Vy'];
        $lines = [
            'Chào bạn, mình đã cập nhật kế hoạch tuần trên kênh nhóm.',
            'Cảm ơn bạn. Mình sẽ xem tài liệu và phản hồi trước chiều mai.',
            'Phần việc của nhóm mình đang đúng tiến độ, chưa có trở ngại mới.',
            'Bạn giúp mình kiểm tra lại nội dung trước khi gửi duyệt nhé.',
            'Mình đã ghi nhận. Khi có kết quả, mình sẽ cập nhật trong cuộc trao đổi này.',
        ];
        for ($i = 1; $i <= 24; $i++) {
            $aNum = $i;
            $bNum = $i + 28;
            $a = sprintf('35000000-0000-4000-8000-%012d', $aNum);
            $b = sprintf('35000000-0000-4000-8000-%012d', $bNum);
            $id = sprintf('85000000-0000-4000-8000-%012d', $i);
            foreach ([$aNum=>$a, $bNum=>$b] as $number=>$uid) {
                ChatReadModel::query()->updateOrCreate(['_id'=>$uid], ['organizationId'=>$org, 'displayName'=>$names[($number - 1) % count($names)].' '.sprintf('%02d', intdiv($number - 1, count($names)) + 1), 'sourceVersion'=>'enterprise-activity-v1', 'syncedAt'=>now()]);
            }
            Conversation::query()->firstOrCreate(['_id'=>$id], ['organizationId'=>$org, 'type'=>'direct', 'directKey'=>$a.':'.$b, 'createdByUserId'=>$a, 'status'=>'active', 'memberCount'=>2, 'updatedAt'=>now()]);
            foreach ([$a,$b] as $uid) {
                ConversationMember::query()->firstOrCreate(['conversationId'=>$id, 'userId'=>$uid], ['organizationId'=>$org, 'memberRole'=>$uid === $a ? 'owner' : 'member', 'membershipStatus'=>'active', 'joinedAt'=>now()->subDays(10), 'unreadCount'=>0, 'isPinned'=>false]);
            }
            foreach ($lines as $index=>$line) {
                $messageId = sprintf('86000000-0000-4000-8000-%012d', $i * 10 + $index);
                Message::query()->firstOrCreate(['_id'=>$messageId], ['organizationId'=>$org, 'conversationId'=>$id, 'clientMessageId'=>$messageId, 'senderUserId'=>$index % 2 ? $b : $a, 'messageType'=>'text', 'bodyMarkdown'=>$line, 'bodyPlaintext'=>$line, 'attachments'=>[], 'mentions'=>[], 'sentAt'=>now()->subDays(8 - intdiv($index, 2))->subMinutes($i), 'createdAt'=>now()]);
            }
        }
    }
}

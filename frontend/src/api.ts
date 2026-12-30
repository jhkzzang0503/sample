// 옛 이름을 다시 내보내기만 한다 (#1248). 앞으로 새 기능은 여기에 줄을 더하지 않고 api/<기능>.ts 를 바로 가져다 쓴다.
export {
  PAGE_SIZE,
  ApiError,
  currentAuthGen,
  bumpAuthGen,
  setHumanOkHandler,
  setUnauthorizedHandler,
  setSuspendedHandler,
  REQUEST_TIMEOUT_MS,
  UPLOAD_TIMEOUT_MS,
  TimeoutError,
} from './api/http';
export { listBoards, listPosts, searchPosts, getPost, createPost, updatePost, reactPost, unreactPost, savePost, unsavePost, deletePost, setSolved, answerStats } from './api/post';
export type { Post, ReactionKind, ReactionState, Board, PostPage, NewPost, QuestionStatus, AnswerStats } from './api/post';
export { COMMENT_MAX, listComments, createComment, likeComment, unlikeComment, deleteComment } from './api/comment';
export type { Comment, CommentLikeState } from './api/comment';
export { listMyPosts, listMyComments, listMySaves, listMyLikes, signup, login, logout, me, updateProfile } from './api/member';
export type { Member, MyComment, MyActivityPage, MySave, SignupForm, ProfileForm } from './api/member';
export { uploadImage, discardUpload } from './api/image';
export type { ImageRef } from './api/image';
export { listAlerts, alertCount, readAlert, readAllAlerts } from './api/notify';
export type { Alert, AlertList } from './api/notify';
export { getHome, getHomePosts } from './api/home';
export type { HomeCard, HomeSort, Home } from './api/home';
export { REPORT_REASONS, REPORT_DETAIL_MAX, reportPost, reportComment } from './api/report';
export type { ReportReason } from './api/report';
export { adminBoards, addAdminBoard, setBoardHidden, adminReports, setReportStatus, adminMembers, setMemberSuspended, adminLog } from './api/admin';
export type { AdminBoard, ReportStatus, AdminReport, AdminPage, AdminReportPage, AdminMember, AdminLogItem } from './api/admin';

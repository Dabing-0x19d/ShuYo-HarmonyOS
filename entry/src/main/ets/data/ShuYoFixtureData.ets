import {
  AnnouncementItem,
  AnnouncementSourceItem,
  CalendarMilestoneItem,
  CampusCardBillItem,
  CampusLandmarkItem,
  ClassroomItem,
  CourseSession,
  ProgressModuleNode,
  RateUnitItem,
  SectionTimeSlot,
  TermScheduleBundle
} from '../model/ShuYoModels';

export const SHU_SECTION_SLOTS: Array<SectionTimeSlot> = [
  { index: 1, startTime: '08:00', endTime: '08:45' },
  { index: 2, startTime: '08:55', endTime: '09:40' },
  { index: 3, startTime: '10:00', endTime: '10:45' },
  { index: 4, startTime: '10:55', endTime: '11:40' },
  { index: 5, startTime: '13:00', endTime: '13:45' },
  { index: 6, startTime: '13:55', endTime: '14:40' },
  { index: 7, startTime: '15:00', endTime: '15:45' },
  { index: 8, startTime: '15:55', endTime: '16:40' },
  { index: 9, startTime: '18:00', endTime: '18:45' },
  { index: 10, startTime: '18:55', endTime: '19:40' },
  { index: 11, startTime: '20:00', endTime: '20:45' },
  { index: 12, startTime: '20:55', endTime: '21:40' }
];

function makeRange(start: number, end: number): Array<number> {
  const arr: Array<number> = [];
  for (let i = start; i <= end; i++) {
    arr.push(i);
  }
  return arr;
}

export function createDemoScheduleBundles(studentName: string, studentId: string): Array<TermScheduleBundle> {
  const term1Sessions: Array<CourseSession> = [
    {
      id: 'c1', courseCode: 'COURSE001', courseName: '课程1', teacherName: '教师1',
      location: '教室1', building: '教学楼1', weekday: 1, startSection: 1, endSection: 2,
      weeksText: '1-16周', weeks: makeRange(1, 16), credit: '2.0', hoursDetail: '学时1',
      campus: '校区1', reminderEnabled: false
    },
    {
      id: 'c2', courseCode: 'COURSE002', courseName: '课程2', teacherName: '教师2',
      location: '教室2', building: '教学楼1', weekday: 1, startSection: 5, endSection: 6,
      weeksText: '1-16周', weeks: makeRange(1, 16), credit: '3.0', hoursDetail: '学时2',
      campus: '校区1', reminderEnabled: false
    },
    {
      id: 'c3', courseCode: 'COURSE003', courseName: '课程3', teacherName: '教师3',
      location: '教室3', building: '教学楼2', weekday: 2, startSection: 3, endSection: 4,
      weeksText: '1-16周', weeks: makeRange(1, 16), credit: '2.0', hoursDetail: '学时3',
      campus: '校区1', reminderEnabled: false
    },
    {
      id: 'c4', courseCode: 'COURSE004', courseName: '课程4', teacherName: '教师4',
      location: '教室4', building: '教学楼2', weekday: 3, startSection: 1, endSection: 4,
      weeksText: '1-16周', weeks: makeRange(1, 16), credit: '4.0', hoursDetail: '学时4',
      campus: '校区1', reminderEnabled: false
    },
    {
      id: 'c5', courseCode: 'COURSE005', courseName: '课程5', teacherName: '教师5',
      location: '教室5', building: '教学楼3', weekday: 4, startSection: 5, endSection: 6,
      weeksText: '1-16周', weeks: makeRange(1, 16), credit: '2.0', hoursDetail: '学时5',
      campus: '校区1', reminderEnabled: false
    },
    {
      id: 'c6', courseCode: 'COURSE006', courseName: '课程6', teacherName: '教师6',
      location: '教室6', building: '教学楼3', weekday: 5, startSection: 9, endSection: 10,
      weeksText: '1-16周', weeks: makeRange(1, 16), credit: '2.0', hoursDetail: '学时6',
      campus: '校区1', reminderEnabled: false
    }
  ];

  const term2Sessions: Array<CourseSession> = [
    {
      id: 's1', courseCode: 'COURSE007', courseName: '课程7', teacherName: '教师7',
      location: '教室7', building: '教学楼1', weekday: 1, startSection: 3, endSection: 4,
      weeksText: '1-10周', weeks: makeRange(1, 10), credit: '3.0', hoursDetail: '学时7',
      campus: '校区1', reminderEnabled: false
    },
    {
      id: 's2', courseCode: 'COURSE008', courseName: '课程8', teacherName: '教师8',
      location: '教室8', building: '教学楼2', weekday: 3, startSection: 5, endSection: 6,
      weeksText: '1-10周', weeks: makeRange(1, 10), credit: '2.0', hoursDetail: '学时8',
      campus: '校区1', reminderEnabled: false
    }
  ];

  return [
    {
      termKey: '2026-3',
      termLabel: '学期1',
      studentName: studentName,
      studentId: studentId,
      majorName: '专业1',
      sessions: term1Sessions
    },
    {
      termKey: '2025-12',
      termLabel: '学期2',
      studentName: studentName,
      studentId: studentId,
      majorName: '专业1',
      sessions: term2Sessions
    }
  ];
}

export function createDemoProgressModules(): Array<ProgressModuleNode> {
  return [
    {
      id: 'mod-1',
      name: '模块1',
      requiredCredits: 30,
      earnedCredits: 10,
      courses: [
        {
          code: 'COURSE001', name: '课程1', status: '已通过', credits: '2.0',
          grade: '90', gradePoint: '3.7', termLabel: '学期1', nature: '类别1'
        },
        {
          code: 'COURSE002', name: '课程2', status: '修读中', credits: '3.0',
          grade: '-', gradePoint: '-', termLabel: '学期1', nature: '类别1'
        }
      ]
    },
    {
      id: 'mod-2',
      name: '模块2',
      requiredCredits: 30,
      earnedCredits: 6,
      courses: [
        {
          code: 'COURSE003', name: '课程3', status: '修读中', credits: '2.0',
          grade: '-', gradePoint: '-', termLabel: '学期1', nature: '类别2'
        },
        {
          code: 'COURSE004', name: '课程4', status: '未修读', credits: '4.0',
          grade: '-', gradePoint: '-', termLabel: '学期2', nature: '类别2'
        }
      ]
    }
  ];
}

export function createDemoClassrooms(): Array<ClassroomItem> {
  return [
    { id: 'r1', roomName: '教室1', buildingName: '教学楼1', campusName: '校区1', floorName: '1层', roomType: '普通教室', seats: 60, occupiedSections: [3, 4] },
    { id: 'r2', roomName: '教室2', buildingName: '教学楼1', campusName: '校区1', floorName: '2层', roomType: '智慧教室', seats: 60, occupiedSections: [5, 6] },
    { id: 'r3', roomName: '教室3', buildingName: '教学楼2', campusName: '校区1', floorName: '1层', roomType: '自修教室', seats: 80, occupiedSections: [] },
    { id: 'r4', roomName: '教室4', buildingName: '教学楼2', campusName: '校区2', floorName: '2层', roomType: '普通教室', seats: 60, occupiedSections: [1, 2] },
    { id: 'r5', roomName: '教室5', buildingName: '教学楼3', campusName: '校区3', floorName: '1层', roomType: '自修教室', seats: 60, occupiedSections: [] }
  ];
}

export function createDemoAnnouncementSources(): Array<AnnouncementSourceItem> {
  return [
    { id: 'src1', name: '来源1', followed: true },
    { id: 'src2', name: '来源2', followed: true },
    { id: 'src3', name: '来源3', followed: false }
  ];
}

export function createDemoAnnouncements(): Array<AnnouncementItem> {
  return [
    {
      id: 'an1',
      title: '公告1',
      sourceId: 'src1',
      sourceName: '来源1',
      dateText: '2026.01.01',
      department: '部门1',
      summary: '公告摘要1',
      paragraphs: ['公告正文1']
    },
    {
      id: 'an2',
      title: '公告2',
      sourceId: 'src2',
      sourceName: '来源2',
      dateText: '2026.01.02',
      department: '部门2',
      summary: '公告摘要2',
      paragraphs: ['公告正文2']
    }
  ];
}

export function createDemoRateUnits(): Array<RateUnitItem> {
  return [
    {
      id: 'ru1', courseCode: 'COURSE001', courseName: '课程1', teacherName: '教师1',
      college: '学院1', credits: '2.0', averageScore: 9.0, reviewCount: 10,
      gradingTag: '给分合理', highlightTags: ['标签1', '标签2'],
      inMySchedule: true, myOverall: 0, myGrading: '', myExperienceTags: []
    },
    {
      id: 'ru2', courseCode: 'COURSE002', courseName: '课程2', teacherName: '教师2',
      college: '学院2', credits: '3.0', averageScore: 8.5, reviewCount: 8,
      gradingTag: '给分宽松', highlightTags: ['标签1', '标签3'],
      inMySchedule: true, myOverall: 0, myGrading: '', myExperienceTags: []
    },
    {
      id: 'ru3', courseCode: 'COURSE003', courseName: '课程3', teacherName: '教师3',
      college: '学院1', credits: '2.0', averageScore: 8.0, reviewCount: 6,
      gradingTag: '给分合理', highlightTags: ['标签2'],
      inMySchedule: true, myOverall: 0, myGrading: '', myExperienceTags: []
    }
  ];
}

export function createDemoCampusCardBills(): Array<CampusCardBillItem> {
  return [
    { id: 'b1', merchant: '商户1', payTime: '时间1', amount: 10.00, daysAgo: 0 },
    { id: 'b2', merchant: '商户2', payTime: '时间2', amount: 12.00, daysAgo: 1 },
    { id: 'b3', merchant: '商户3', payTime: '时间3', amount: -50.00, daysAgo: 2 }
  ];
}

export function createDemoLandmarks(): Array<CampusLandmarkItem> {
  return [
    { id: 'lm1', name: '地点1', campus: '校区1', category: '分类1', walkHint: '位置提示1', description: '地点说明1' },
    { id: 'lm2', name: '地点2', campus: '校区1', category: '分类2', walkHint: '位置提示2', description: '地点说明2' },
    { id: 'lm3', name: '地点3', campus: '校区2', category: '分类1', walkHint: '位置提示3', description: '地点说明3' }
  ];
}

export function createDemoCalendarMilestones(): Array<CalendarMilestoneItem> {
  return [
    { weekRange: '第 1 周', dateRange: '日期1', title: '节点1', detail: '说明1' },
    { weekRange: '第 2 周', dateRange: '日期2', title: '节点2', detail: '说明2' },
    { weekRange: '第 3 周', dateRange: '日期3', title: '节点3', detail: '说明3' }
  ];
}

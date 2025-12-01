/*
 * 线程管理系统统一类型定义
 * 定义线程状态、任务类型、配置接口等核心类型
 */

// 线程类型枚举
export enum ThreadType {
  WORKER = 'worker',
  TASKPOOL = 'taskpool'
}

// 线程状态枚举
export enum ThreadStatus {
  IDLE = 'idle',           // 空闲
  RUNNING = 'running',     // 运行中
  BUSY = 'busy',          // 繁忙
  ERROR = 'error',        // 错误
  TERMINATED = 'terminated' // 已终止
}

// 任务优先级枚举
export enum TaskPriority {
  LOW = 'low',
  NORMAL = 'normal',
  HIGH = 'high',
  URGENT = 'urgent'
}

// 任务类型枚举
export enum TaskType {
  // 通信任务
  HTTP_REQUEST = 'http_request',
  MQTT_MESSAGE = 'mqtt_message',
  SERIAL_COMMUNICATION = 'serial_communication',
  
  // 数据处理任务
  DATA_ENCRYPTION = 'data_encryption',
  DATA_DECRYPTION = 'data_decryption',
  DATA_TRANSFORMATION = 'data_transformation',
  
  // 缓存任务
  CACHE_OPERATION = 'cache_operation',
  CACHE_CLEANUP = 'cache_cleanup',
  
  // 文件操作任务
  FILE_UPLOAD = 'file_upload',
  FILE_DOWNLOAD = 'file_download',
  FILE_COPY = 'file_copy',
  
  // 自定义任务
  CUSTOM = 'custom'
}

// 任务执行结果
export interface TaskResult<T = ESObject> {
  success: boolean;
  data?: T;
  error?: string;
  executionTime?: number;
  threadId?: string;
  threadType?: ThreadType;
}

// 任务定义接口
export interface ThreadTask<T = ESObject, R = ESObject> {
  id: string;
  type: TaskType;
  priority: TaskPriority;
  payload: T;
  timeout?: number;
  retryCount?: number;
  createdAt: number;
  startedAt?: number;
  completedAt?: number;
  callback?: (result: TaskResult<R>) => void;
}

// Worker线程信息
export interface WorkerThreadInfo {
  id: string;
  name: string;
  scriptPath: string;
  status: ThreadStatus;
  currentTask?: ThreadTask;
  createdAt: number;
  lastActiveAt: number;
  taskCount: number;
  errorCount: number;
}

// TaskPool任务信息
export interface TaskPoolInfo {
  activeTaskCount: number;
  queuedTaskCount: number;
  completedTaskCount: number;
  errorTaskCount: number;
  maxConcurrency: number;
}

// 线程池配置
export interface WorkerPoolConfig {
  maxWorkers: number;
  workerTimeout: number;
  taskQueueSize: number;
  autoCleanup: boolean;
  cleanupInterval: number;
}

// TaskPool配置
export interface TaskPoolConfig {
  maxConcurrency: number;
  taskTimeout: number;
  enableRetry: boolean;
  maxRetryCount: number;
  retryDelay: number;
}

// 线程管理器配置
export interface ThreadManagerConfig {
  workerPoolConfig: WorkerPoolConfig;
  taskPoolConfig: TaskPoolConfig;
  enableMonitoring: boolean;
  monitoringInterval: number;
  enablePerformanceAnalysis: boolean;
}

// 线程监控数据
export interface ThreadMonitorData {
  totalWorkers: number;
  activeWorkers: number;
  idleWorkers: number;
  errorWorkers: number;
  totalTasks: number;
  runningTasks: number;
  completedTasks: number;
  failedTasks: number;
  averageExecutionTime: number;
  cpuUsage?: number;
  memoryUsage?: number;
  lastUpdateTime: number;
}

export interface ResourceUtilization{
  cpu: number;
  memory: number;
  threads: number;
};

// 性能统计数据
export interface PerformanceMetrics {
  tasksByType: Record<string, number>;
  tasksByPriority: Record<string, number>;
  averageExecutionTimeByType: Record<string, number>;
  errorRateByType: Record<string, number>;
  throughputPerSecond: number;
  peakConcurrency: number;
  resourceUtilization: ResourceUtilization;
}

// 错误信息接口
export interface ThreadError {
  code: string;
  message: string;
  threadId?: string;
  taskId?: string;
  timestamp: number;
  stackTrace?: string;
}

// 线程事件类型
export enum ThreadEventType {
  WORKER_CREATED = 'worker_created',
  WORKER_DESTROYED = 'worker_destroyed',
  WORKER_ERROR = 'worker_error',
  TASK_STARTED = 'task_started',
  TASK_COMPLETED = 'task_completed',
  TASK_FAILED = 'task_failed',
  TASK_TIMEOUT = 'task_timeout',
  POOL_FULL = 'pool_full',
  PERFORMANCE_WARNING = 'performance_warning'
}

// 线程事件接口
export interface ThreadEvent {
  type: ThreadEventType;
  timestamp: number;
  data: ESObject;
  threadId?: string;
  taskId?: string;
}

// 线程事件监听器
export type ThreadEventListener = (event: ThreadEvent) => void;

// 任务执行上下文
export interface TaskExecutionContext {
  taskId: string;
  startTime: number;
  timeout: number;
  retryCount: number;
  maxRetries: number;
  threadType: ThreadType;
  threadId?: string;
}

// 默认配置常量
export const DEFAULT_WORKER_POOL_CONFIG: WorkerPoolConfig = {
  maxWorkers: 4,
  workerTimeout: 30000,
  taskQueueSize: 100,
  autoCleanup: true,
  cleanupInterval: 60000
};

export const DEFAULT_TASKPOOL_CONFIG: TaskPoolConfig = {
  maxConcurrency: 8,
  taskTimeout: 10000,
  enableRetry: true,
  maxRetryCount: 3,
  retryDelay: 1000
};

export const DEFAULT_THREAD_MANAGER_CONFIG: ThreadManagerConfig = {
  workerPoolConfig: DEFAULT_WORKER_POOL_CONFIG,
  taskPoolConfig: DEFAULT_TASKPOOL_CONFIG,
  enableMonitoring: true,
  monitoringInterval: 5000,
  enablePerformanceAnalysis: true
};

// 工具函数：生成任务ID
export function generateTaskId(): string {
  return `task_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`;
}

// 工具函数：生成Worker ID
export function generateWorkerId(): string {
  return `worker_${Date.now()}_${Math.random().toString(36).substring(2, 9)}`;
}

// 工具函数：计算任务执行时间
export function calculateExecutionTime(startTime: number, endTime: number): number {
  return endTime - startTime;
}

// 工具函数：检查任务是否超时
export function isTaskTimeout(task: ThreadTask, currentTime: number): boolean {
  if (!task.timeout || !task.startedAt) {
    return false;
  }
  return currentTime - task.startedAt > task.timeout;
}

// 工具函数：获取任务优先级权重
export function getTaskPriorityWeight(priority: TaskPriority): number {
  switch (priority) {
    case TaskPriority.URGENT:
      return 4;
    case TaskPriority.HIGH:
      return 3;
    case TaskPriority.NORMAL:
      return 2;
    case TaskPriority.LOW:
      return 1;
    default:
      return 2;
  }
}

// Worker消息接口（替代MessageEvent）
export interface WorkerMessage<T = ESObject> {
  data: T;
  target?: ESObject;
  type?: string;
}

// Worker错误事件接口
export interface WorkerErrorEvent {
  message: string;
  filename?: string;
  lineno?: number;
  colno?: number;
  error?: Error;
}

// Worker池统计信息接口
export interface WorkerPoolStatistics {
  totalWorkers: number;
  idleWorkers: number;
  runningWorkers: number;
  errorWorkers: number;
  queuedTasks: number;
  totalTasks: number;
}

// TaskPool统计信息接口  
export interface TaskPoolStatistics {
  totalTasksSubmitted: number;
  totalTasksCompleted: number;
  totalTasksFailed: number;
  totalTasksCancelled: number;
  averageExecutionTime: number;
  peakConcurrency: number;
}

// 监控器配置接口
export interface MonitorConfig {
  enableCPUMonitoring: boolean;
  enableMemoryMonitoring: boolean;
  enablePerformanceMonitoring: boolean;
  monitoringInterval: number;
  historyRetentionTime: number;
  alertThresholds: AlertThresholds;
}

// 告警阈值接口
export interface AlertThresholds {
  cpuUsage: number;
  memoryUsage: number;
  errorRate: number;
  taskTimeout: number;
  queueSize: number;
  responseTime: number;
}

// 历史数据点接口
export interface HistoryDataPoint {
  timestamp: number;
  totalTasks: number;
  runningTasks: number;
  averageExecutionTime: number;
  cpuUsage: number;
  memoryUsage: number;
}

// 告警信息接口
export interface AlertInfo {
  type: string;
  level: string;
  message: string;
  timestamp: number;
  acknowledged: boolean;
}

// 通信任务配置接口
export interface CommunicationTaskConfig {
  type: TaskType;
  endpoint?: string;
  method?: string;
  headers?: Record<string, string>;
  timeout?: number;
  retryConfig?: RetryConfig;
}

// 重试配置接口
export interface RetryConfig {
  maxRetries: number;
  retryDelay: number;
  backoffMultiplier: number;
  maxRetryDelay: number;
}

// 通信调度器统计接口
export interface CommunicationSchedulerStats {
  totalRequests: number;
  successfulRequests: number;
  failedRequests: number;
  averageResponseTime: number;
  requestsByType: Record<string, number>;
}

// 数据转换结果接口
export interface DataTransformResult {
  type: string;
  length?: number;
  data?: Array<IndexValuePair>;
  keys?: string[];
  transformed?: ESObject | boolean;
  value?: ESObject;
}

// 索引值对接口
export interface IndexValuePair {
  index: number;
  value: ESObject;
}

// 自定义任务结果接口
export interface CustomTaskResult {
  input: ESObject;
  output: string;
  taskId?: string;
  taskType?: TaskType;
}

// 告警消息数据接口
export interface AlertMessageData {
  type: string;
  errorRate?: number;
  cpuUsage?: number;
  memoryUsage?: number;
  responseTime?: number;
  threshold?: number;
}

// 缓存项接口
export interface CacheItem {
  timestamp: number;
  errorRate: number;
  throughput: number;
  efficiency: number;
  stability: number;
} 
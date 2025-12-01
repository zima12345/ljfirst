/*
 * 统一线程管理器
 * 整合Worker池和TaskPool管理器，提供统一API，实现智能任务调度
 */
import { WorkerPool } from './WorkerPool';
import { TaskPoolManager } from './TaskPoolManager';
import {
  ThreadTask,
  TaskResult,
  ThreadManagerConfig,
  ThreadMonitorData,
  PerformanceMetrics,
  ThreadType,
  TaskType,
  TaskPriority,
  ThreadStatus,
  ThreadEventType,
  ThreadEvent,
  ThreadEventListener,
  DEFAULT_THREAD_MANAGER_CONFIG,
  generateTaskId
} from './ThreadTypes';
import Logger from '../model/Logger';

const TAG: string = '[ThreadManager]';

/**
 * 任务调度策略
 */
enum SchedulingStrategy {
  AUTO = 'auto',           // 自动选择
  PREFER_WORKER = 'prefer_worker',     // 优先使用Worker
  PREFER_TASKPOOL = 'prefer_taskpool', // 优先使用TaskPool
  FORCE_WORKER = 'force_worker',       // 强制使用Worker
  FORCE_TASKPOOL = 'force_taskpool'    // 强制使用TaskPool
}

/**
 * 任务调度规则
 */
interface SchedulingRule {
  taskTypes: TaskType[];
  threadType: ThreadType;
  priority: number;
  condition?: (task: ThreadTask) => boolean;
}

/**
 * 统一线程管理器
 */
export class ThreadManager {
  private static instance: ThreadManager;
  private workerPool: WorkerPool;
  private taskPoolManager: TaskPoolManager;
  private config: ThreadManagerConfig;
  private eventListeners: ThreadEventListener[] = [];
  private isInitialized: boolean = false;
  
  // 调度相关
  private schedulingStrategy: SchedulingStrategy = SchedulingStrategy.AUTO;
  private schedulingRules: SchedulingRule[] = [];
  
  // 监控相关
  private monitorTimer: number | null = null;
  private performanceTimer: number | null = null;
  private monitorData: ThreadMonitorData;
  private performanceMetrics: PerformanceMetrics;

  private constructor(config?: Partial<ThreadManagerConfig>) {
    this.config = {
      workerPoolConfig: config?.workerPoolConfig || DEFAULT_THREAD_MANAGER_CONFIG.workerPoolConfig,
      taskPoolConfig: config?.taskPoolConfig || DEFAULT_THREAD_MANAGER_CONFIG.taskPoolConfig,
      enableMonitoring: config?.enableMonitoring !== undefined ? config.enableMonitoring : DEFAULT_THREAD_MANAGER_CONFIG.enableMonitoring,
      monitoringInterval: config?.monitoringInterval || DEFAULT_THREAD_MANAGER_CONFIG.monitoringInterval,
      enablePerformanceAnalysis: config?.enablePerformanceAnalysis !== undefined ? config.enablePerformanceAnalysis : DEFAULT_THREAD_MANAGER_CONFIG.enablePerformanceAnalysis
    };

    // 初始化子管理器
    this.workerPool = WorkerPool.getInstance(this.config.workerPoolConfig);
    this.taskPoolManager = TaskPoolManager.getInstance(this.config.taskPoolConfig);

    // 初始化监控数据
    this.monitorData = this.createInitialMonitorData();
    this.performanceMetrics = this.createInitialPerformanceMetrics();

    // 设置默认调度规则
    this.setupDefaultSchedulingRules();
  }

  /**
   * 获取单例实例
   */
  public static getInstance(config?: Partial<ThreadManagerConfig>): ThreadManager {
    if (!ThreadManager.instance) {
      ThreadManager.instance = new ThreadManager(config);
    }
    return ThreadManager.instance;
  }

  /**
   * 初始化线程管理器
   */
  public async initialize(): Promise<boolean> {
    if (this.isInitialized) {
      return true;
    }

    try {
      // 初始化子管理器
      const workerPoolInit: boolean = await this.workerPool.initialize();
      const taskPoolInit: boolean = await this.taskPoolManager.initialize();

      if (!workerPoolInit || !taskPoolInit) {
        Logger.error(TAG, 'Failed to initialize sub-managers');
        return false;
      }

      // 设置事件监听
      this.setupEventListeners();

      // 启动监控
      if (this.config.enableMonitoring) {
        this.startMonitoring();
      }

      // 启动性能分析
      if (this.config.enablePerformanceAnalysis) {
        this.startPerformanceAnalysis();
      }

      this.isInitialized = true;
      Logger.info(TAG, 'Thread manager initialized successfully');
      return true;
    } catch (error) {
      Logger.error(TAG, `Failed to initialize thread manager: ${error}`);
      return false;
    }
  }

  /**
   * 提交任务（智能调度）
   */
  public async submitTask(task: ThreadTask): Promise<boolean> {
    if (!this.isInitialized) {
      Logger.error(TAG, 'Thread manager not initialized');
      return false;
    }

    try {
      // 确保任务有ID
      if (!task.id) {
        task.id = generateTaskId();
      }

      // 任务调度决策
      const threadType: ThreadType = this.scheduleTask(task);
      
      // 更新性能指标
      this.updatePerformanceMetrics(task);

      // 发送任务调度事件
      this.emitEvent(ThreadEventType.TASK_STARTED, {
        taskId: task.id,
        taskType: task.type,
        priority: task.priority,
        scheduledThreadType: threadType
      });

      let result: boolean;
      
      if (threadType === ThreadType.WORKER) {
        result = this.workerPool.submitTask(task);
      } else {
        result = await this.taskPoolManager.submitTask(task);
      }

      if (result) {
        Logger.info(TAG, `Task ${task.id} scheduled to ${threadType}`);
      } else {
        Logger.warn(TAG, `Failed to schedule task ${task.id} to ${threadType}`);
      }

      return result;
    } catch (error) {
      Logger.error(TAG, `Failed to submit task: ${error}`);
      return false;
    }
  }

  /**
   * 任务调度决策
   */
  private scheduleTask(task: ThreadTask): ThreadType {
    // 检查强制策略
    switch (this.schedulingStrategy) {
      case SchedulingStrategy.FORCE_WORKER:
        return ThreadType.WORKER;
      case SchedulingStrategy.FORCE_TASKPOOL:
        return ThreadType.TASKPOOL;
    }

    // 检查调度规则
    for (const rule of this.schedulingRules) {
      if (rule.taskTypes.includes(task.type)) {
        if (!rule.condition || rule.condition(task)) {
          return rule.threadType;
        }
      }
    }

    // 自动调度逻辑
    return this.autoScheduleTask(task);
  }

  /**
   * 自动调度逻辑
   */
  private autoScheduleTask(task: ThreadTask): ThreadType {
    // 获取当前状态
    const workerStats = this.workerPool.getStatistics();
    const taskPoolStats = this.taskPoolManager.getStatistics();

    // 基于任务类型的默认策略
    const longRunningTasks: TaskType[] = [
      TaskType.HTTP_REQUEST,
      TaskType.MQTT_MESSAGE,
      TaskType.SERIAL_COMMUNICATION,
      TaskType.FILE_UPLOAD,
      TaskType.FILE_DOWNLOAD,
      TaskType.FILE_COPY
    ];

    const computeTasks: TaskType[] = [
      TaskType.DATA_ENCRYPTION,
      TaskType.DATA_DECRYPTION,
      TaskType.DATA_TRANSFORMATION,
      TaskType.CACHE_OPERATION,
      TaskType.CACHE_CLEANUP
    ];

    // 长时间运行的任务优先使用Worker
    if (longRunningTasks.includes(task.type)) {
      if (workerStats.idleWorkers > 0) {
        return ThreadType.WORKER;
      }
    }

    // 计算密集型任务优先使用TaskPool
    if (computeTasks.includes(task.type)) {
      if (taskPoolStats.activeTaskCount < (taskPoolStats as ESObject)['maxConcurrency']) {
        return ThreadType.TASKPOOL;
      }
    }

    // 负载均衡：选择负载较低的线程类型
    const workerLoad: number = workerStats.totalWorkers > 0 ? 
      (workerStats.runningWorkers / workerStats.totalWorkers) : 1;
    const taskPoolLoad: number = (taskPoolStats as ESObject)['maxConcurrency'] > 0 ? 
      (taskPoolStats.activeTaskCount / (taskPoolStats as ESObject)['maxConcurrency']) : 1;

    // 考虑优先级
    if (task.priority === TaskPriority.URGENT || task.priority === TaskPriority.HIGH) {
      // 高优先级任务选择负载最低的
      return workerLoad <= taskPoolLoad ? ThreadType.WORKER : ThreadType.TASKPOOL;
    }

    // 默认策略：TaskPool处理短任务，Worker处理长任务
    return task.timeout && task.timeout < 5000 ? ThreadType.TASKPOOL : ThreadType.WORKER;
  }

  /**
   * 创建Worker线程
   */
  public createWorker(name: string, scriptPath: string): string | null {
    return this.workerPool.createWorker(name, scriptPath);
  }

  /**
   * 取消任务
   */
  public cancelTask(taskId: string): boolean {
    // 尝试从TaskPool取消
    if (this.taskPoolManager.cancelTask(taskId)) {
      Logger.info(TAG, `Task ${taskId} cancelled from TaskPool`);
      return true;
    }

    // Worker任务无法直接取消，但可以记录
    Logger.warn(TAG, `Cannot cancel Worker task ${taskId} - Worker tasks cannot be cancelled once started`);
    return false;
  }

  /**
   * 获取线程监控数据
   */
  public getMonitorData(): ThreadMonitorData {
    this.updateMonitorData();
    return this.monitorData;
  }

  /**
   * 获取性能指标
   */
  public getPerformanceMetrics(): PerformanceMetrics {
    return this.performanceMetrics;
  }

  /**
   * 获取统计信息
   */
  public getStatistics(): Record<string, ESObject> {
    const workerStats = this.workerPool.getStatistics();
    const taskPoolStats = this.taskPoolManager.getStatistics();

    return {
      "worker": workerStats,
      "taskPool": taskPoolStats,
      "monitor": this.monitorData,
      "performance": this.performanceMetrics
    };
  }

  /**
   * 设置调度策略
   */
  public setSchedulingStrategy(strategy: SchedulingStrategy): void {
    this.schedulingStrategy = strategy;
    Logger.info(TAG, `Scheduling strategy set to: ${strategy}`);
  }

  /**
   * 添加调度规则
   */
  public addSchedulingRule(rule: SchedulingRule): void {
    this.schedulingRules.push(rule);
    // 按优先级排序
    this.schedulingRules.sort((a, b) => b.priority - a.priority);
    Logger.info(TAG, `Scheduling rule added for task types: ${rule.taskTypes.join(', ')}`);
  }

  /**
   * 清除所有调度规则
   */
  public clearSchedulingRules(): void {
    this.schedulingRules = [];
    this.setupDefaultSchedulingRules();
    Logger.info(TAG, 'All scheduling rules cleared, default rules restored');
  }

  /**
   * 设置默认调度规则
   */
  private setupDefaultSchedulingRules(): void {
    // 通信任务使用Worker
    this.schedulingRules.push({
      taskTypes: [TaskType.HTTP_REQUEST, TaskType.MQTT_MESSAGE, TaskType.SERIAL_COMMUNICATION],
      threadType: ThreadType.WORKER,
      priority: 90
    });

    // 加密解密任务使用TaskPool
    this.schedulingRules.push({
      taskTypes: [TaskType.DATA_ENCRYPTION, TaskType.DATA_DECRYPTION, TaskType.DATA_TRANSFORMATION],
      threadType: ThreadType.TASKPOOL,
      priority: 80
    });

    // 文件操作使用Worker
    this.schedulingRules.push({
      taskTypes: [TaskType.FILE_UPLOAD, TaskType.FILE_DOWNLOAD, TaskType.FILE_COPY],
      threadType: ThreadType.WORKER,
      priority: 70
    });

    // 缓存操作使用TaskPool
    this.schedulingRules.push({
      taskTypes: [TaskType.CACHE_OPERATION, TaskType.CACHE_CLEANUP],
      threadType: ThreadType.TASKPOOL,
      priority: 60
    });
  }

  /**
   * 设置事件监听
   */
  private setupEventListeners(): void {
    // 监听Worker池事件
    this.workerPool.addEventListener((event: ThreadEvent) => {
      this.handleSubManagerEvent(event, 'WorkerPool');
    });

    // 监听TaskPool管理器事件
    this.taskPoolManager.addEventListener((event: ThreadEvent) => {
      this.handleSubManagerEvent(event, 'TaskPoolManager');
    });
  }

  /**
   * 处理子管理器事件
   */
  private handleSubManagerEvent(event: ThreadEvent, source: string): void {
    // 转发事件给监听器
    this.emitEvent(event.type, {
      source: source,
      originalEvent: event
    });

    // 更新监控数据
    if (this.config.enableMonitoring) {
      this.updateMonitorData();
    }
  }

  /**
   * 启动监控
   */
  private startMonitoring(): void {
    this.monitorTimer = setInterval(() => {
      this.updateMonitorData();
      this.checkPerformanceWarnings();
    }, this.config.monitoringInterval);

    Logger.info(TAG, 'Monitoring started');
  }

  /**
   * 启动性能分析
   */
  private startPerformanceAnalysis(): void {
    this.performanceTimer = setInterval(() => {
      this.analyzePerformance();
    }, this.config.monitoringInterval * 2); // 性能分析间隔是监控间隔的2倍

    Logger.info(TAG, 'Performance analysis started');
  }

  /**
   * 更新监控数据
   */
  private updateMonitorData(): void {
    const workerStats = this.workerPool.getStatistics();
    const taskPoolStats = this.taskPoolManager.getStatistics();

    this.monitorData = {
      totalWorkers: workerStats.totalWorkers,
      activeWorkers: workerStats.runningWorkers,
      idleWorkers: workerStats.idleWorkers,
      errorWorkers: workerStats.errorWorkers,
      totalTasks: workerStats.totalTasks + taskPoolStats.totalTasksSubmitted,
      runningTasks: workerStats.runningWorkers + taskPoolStats.activeTaskCount,
      completedTasks: workerStats.totalTasks + taskPoolStats.totalTasksCompleted,
      failedTasks: taskPoolStats.totalTasksFailed,
      averageExecutionTime: taskPoolStats.averageExecutionTime,
      lastUpdateTime: Date.now()
    };
  }

  /**
   * 更新性能指标
   */
  private updatePerformanceMetrics(task: ThreadTask): void {
    // 按类型统计任务
    const taskType: string = task.type.toString();
    if (!this.performanceMetrics.tasksByType[taskType]) {
      this.performanceMetrics.tasksByType[taskType] = 0;
    }
    this.performanceMetrics.tasksByType[taskType]++;

    // 按优先级统计任务
    const priority: string = task.priority.toString();
    if (!this.performanceMetrics.tasksByPriority[priority]) {
      this.performanceMetrics.tasksByPriority[priority] = 0;
    }
    this.performanceMetrics.tasksByPriority[priority]++;

    // 更新峰值并发数
    const currentConcurrency: number = this.monitorData.runningTasks;
    if (currentConcurrency > this.performanceMetrics.peakConcurrency) {
      this.performanceMetrics.peakConcurrency = currentConcurrency;
    }
  }

  /**
   * 性能分析
   */
  private analyzePerformance(): void {
    // 计算吞吐量
    const now: number = Date.now();
    const timeDiff: number = now - (this.performanceMetrics.resourceUtilization as ESObject)['lastCalculated'] || now;
    if (timeDiff > 0) {
      this.performanceMetrics.throughputPerSecond = 
        (this.monitorData.completedTasks * 1000) / timeDiff;
    }

    // 更新资源利用率（模拟）
    this.performanceMetrics.resourceUtilization = {
      cpu: Math.min(90, (this.monitorData.runningTasks / this.monitorData.totalWorkers) * 100),
      memory: Math.min(85, (this.monitorData.totalTasks / 1000) * 100),
      threads: (this.monitorData.activeWorkers / this.monitorData.totalWorkers) * 100
    };
    
    (this.performanceMetrics.resourceUtilization as ESObject)['lastCalculated'] = now;
  }

  /**
   * 检查性能警告
   */
  private checkPerformanceWarnings(): void {
    // 检查错误率
    const errorRate: number = this.monitorData.totalTasks > 0 ? 
      (this.monitorData.failedTasks / this.monitorData.totalTasks) * 100 : 0;

    if (errorRate > 10) {
      this.emitEvent(ThreadEventType.PERFORMANCE_WARNING, {
        type: 'high_error_rate',
        errorRate: errorRate,
        threshold: 10
      });
    }

    // 检查资源利用率
    if (this.performanceMetrics.resourceUtilization.cpu > 90) {
      this.emitEvent(ThreadEventType.PERFORMANCE_WARNING, {
        type: 'high_cpu_usage',
        cpuUsage: this.performanceMetrics.resourceUtilization.cpu,
        threshold: 90
      });
    }

    if (this.performanceMetrics.resourceUtilization.memory > 85) {
      this.emitEvent(ThreadEventType.PERFORMANCE_WARNING, {
        type: 'high_memory_usage',
        memoryUsage: this.performanceMetrics.resourceUtilization.memory,
        threshold: 85
      });
    }
  }

  /**
   * 创建初始监控数据
   */
  private createInitialMonitorData(): ThreadMonitorData {
    return {
      totalWorkers: 0,
      activeWorkers: 0,
      idleWorkers: 0,
      errorWorkers: 0,
      totalTasks: 0,
      runningTasks: 0,
      completedTasks: 0,
      failedTasks: 0,
      averageExecutionTime: 0,
      lastUpdateTime: Date.now()
    };
  }

  /**
   * 创建初始性能指标
   */
  private createInitialPerformanceMetrics(): PerformanceMetrics {
    return {
      tasksByType: {},
      tasksByPriority: {},
      averageExecutionTimeByType: {},
      errorRateByType: {},
      throughputPerSecond: 0,
      peakConcurrency: 0,
      resourceUtilization: {
        cpu: 0,
        memory: 0,
        threads: 0
      }
    };
  }

  /**
   * 销毁线程管理器
   */
  public destroy(): void {
    // 停止监控
    if (this.monitorTimer) {
      clearInterval(this.monitorTimer);
      this.monitorTimer = null;
    }

    if (this.performanceTimer) {
      clearInterval(this.performanceTimer);
      this.performanceTimer = null;
    }

    // 销毁子管理器
    this.workerPool.destroy();
    this.taskPoolManager.destroy();

    this.isInitialized = false;
    Logger.info(TAG, 'Thread manager destroyed');
  }

  /**
   * 添加事件监听器
   */
  public addEventListener(listener: ThreadEventListener): void {
    this.eventListeners.push(listener);
  }

  /**
   * 移除事件监听器
   */
  public removeEventListener(listener: ThreadEventListener): void {
    const index: number = this.eventListeners.indexOf(listener);
    if (index > -1) {
      this.eventListeners.splice(index, 1);
    }
  }

  /**
   * 发送事件
   */
  private emitEvent(type: ThreadEventType, data: ESObject): void {
    const event: ThreadEvent = {
      type: type,
      timestamp: Date.now(),
      data: data
    };

    for (const listener of this.eventListeners) {
      try {
        listener(event);
      } catch (error) {
        Logger.error(TAG, `Event listener error: ${error}`);
      }
    }
  }
}

// 导出单例实例
export const threadManager: ThreadManager = ThreadManager.getInstance(); 
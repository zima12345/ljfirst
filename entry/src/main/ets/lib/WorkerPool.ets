/*
 * Worker线程池管理器
 * 管理Worker线程的创建、销毁、任务分发和负载均衡
 */
import { worker } from '@kit.ArkTS';
import {
  ThreadTask,
  TaskResult,
  WorkerThreadInfo,
  WorkerPoolConfig,
  ThreadStatus,
  TaskPriority,
  ThreadType,
  ThreadEventType,
  ThreadEvent,
  ThreadEventListener,
  DEFAULT_WORKER_POOL_CONFIG,
  generateWorkerId,
  getTaskPriorityWeight,
  isTaskTimeout,
  WorkerMessage,
  WorkerPoolStatistics,
  WorkerErrorEvent
} from './ThreadTypes';
import Logger from '../model/Logger';

const TAG: string = '[WorkerPool]';

/**
 * Worker线程包装类
 * 封装单个Worker线程的管理功能
 */
class WorkerWrapper {
  public info: WorkerThreadInfo;
  private worker: worker.ThreadWorker | null = null;
  private currentTask: ThreadTask | null = null;
  private taskTimeout: number | null = null;
  private eventCallback?: (event: ThreadEvent) => void;

  constructor(id: string, name: string, scriptPath: string, eventCallback?: (event: ThreadEvent) => void) {
    this.info = {
      id: id,
      name: name,
      scriptPath: scriptPath,
      status: ThreadStatus.IDLE,
      createdAt: Date.now(),
      lastActiveAt: Date.now(),
      taskCount: 0,
      errorCount: 0
    };
    this.eventCallback = eventCallback;
    this.createWorker();
  }

  /**
   * 创建Worker线程
   */
  private createWorker(): void {
    try {
      this.worker = new worker.ThreadWorker(this.info.scriptPath);
      this.setupWorkerEvents();
      this.info.status = ThreadStatus.IDLE;
      this.info.lastActiveAt = Date.now();
      
      this.emitEvent(ThreadEventType.WORKER_CREATED, {
        workerId: this.info.id,
        scriptPath: this.info.scriptPath
      });
      
      Logger.info(TAG, `Worker ${this.info.id} created successfully`);
    } catch (error) {
      this.info.status = ThreadStatus.ERROR;
      this.info.errorCount++;
      
      this.emitEvent(ThreadEventType.WORKER_ERROR, {
        workerId: this.info.id,
        error: error.toString()
      });
      
      Logger.error(TAG, `Failed to create worker ${this.info.id}: ${error}`);
    }
  }

  /**
   * 设置Worker事件监听
   */
  private setupWorkerEvents(): void {
    if (!this.worker) return;

    // 监听消息
    this.worker.onmessage = (event) => {
      this.handleWorkerMessage(event);
    };

    // 监听错误
    this.worker.onerror = (error) => {
      this.handleWorkerError(new Error(error?.message || 'Worker error'));
    };

    // 监听消息错误
    this.worker.onmessageerror = (error) => {
      const workerError: WorkerErrorEvent = {
        message: error?.data || 'Message error',
        filename: '',
        lineno: 0,
        colno: 0
      };
      this.handleWorkerMessageError(workerError);
    };

    // 监听退出
    this.worker.onexit = (code) => {
      this.handleWorkerExit(code);
    };
  }

  /**
   * 处理Worker消息
   */
  private handleWorkerMessage(event: WorkerMessage): void {
    if (!this.currentTask) {
      Logger.warn(TAG, `Worker ${this.info.id} received message but no current task`);
      return;
    }

    const endTime: number = Date.now();
    const executionTime: number = endTime - (this.currentTask.startedAt || endTime);
    
    // 清除超时定时器
    if (this.taskTimeout) {
      clearTimeout(this.taskTimeout);
      this.taskTimeout = null;
    }

    // 构建结果
    const result: TaskResult = {
      success: true,
      data: event.data,
      executionTime: executionTime,
      threadId: this.info.id,
      threadType: ThreadType.WORKER
    };

    // 调用任务回调
    if (this.currentTask.callback) {
      this.currentTask.callback(result);
    }

    // 发送任务完成事件
    this.emitEvent(ThreadEventType.TASK_COMPLETED, {
      taskId: this.currentTask.id,
      workerId: this.info.id,
      executionTime: executionTime
    });

    // 更新状态
    this.currentTask.completedAt = endTime;
    this.info.taskCount++;
    this.info.lastActiveAt = endTime;
    this.info.status = ThreadStatus.IDLE;
    this.info.currentTask = undefined;
    this.currentTask = null;

    Logger.info(TAG, `Task ${result} completed on worker ${this.info.id} in ${executionTime}ms`);
  }

  /**
   * 处理Worker错误
   */
  private handleWorkerError(error: Error): void {
    this.info.status = ThreadStatus.ERROR;
    this.info.errorCount++;
    this.info.lastActiveAt = Date.now();

    if (this.currentTask) {
      const result: TaskResult = {
        success: false,
        error: error.message,
        threadId: this.info.id,
        threadType: ThreadType.WORKER
      };

      if (this.currentTask.callback) {
        this.currentTask.callback(result);
      }

      this.emitEvent(ThreadEventType.TASK_FAILED, {
        taskId: this.currentTask.id,
        workerId: this.info.id,
        error: error.message
      });

      this.currentTask = null;
      this.info.currentTask = undefined;
    }

    this.emitEvent(ThreadEventType.WORKER_ERROR, {
      workerId: this.info.id,
      error: error.message
    });

    Logger.error(TAG, `Worker ${this.info.id} error: ${error.message}`);
  }

  /**
   * 处理Worker消息错误
   */
  private handleWorkerMessageError(error: WorkerErrorEvent): void {
    Logger.error(TAG, `Worker ${this.info.id} message error: ${error.message}`);
    this.handleWorkerError(new Error('Message error'));
  }

  /**
   * 处理Worker退出
   */
  private handleWorkerExit(code: number): void {
    this.info.status = ThreadStatus.TERMINATED;
    this.info.lastActiveAt = Date.now();

    this.emitEvent(ThreadEventType.WORKER_DESTROYED, {
      workerId: this.info.id,
      exitCode: code
    });

    Logger.info(TAG, `Worker ${this.info.id} exited with code ${code}`);
  }

  /**
   * 执行任务
   */
  public executeTask(task: ThreadTask): boolean {
    if (!this.worker || this.info.status !== ThreadStatus.IDLE) {
      return false;
    }

    try {
      this.currentTask = task;
      this.info.currentTask = task;
      this.info.status = ThreadStatus.RUNNING;
      this.info.lastActiveAt = Date.now();
      
      // 设置任务开始时间
      task.startedAt = Date.now();

      // 设置超时定时器
      if (task.timeout) {
        this.taskTimeout = setTimeout(() => {
          this.handleTaskTimeout();
        }, task.timeout);
      }

      // 发送任务到Worker
      this.worker.postMessage({
        taskId: task.id,
        type: task.type,
        payload: task.payload,
        priority: task.priority
      });

      this.emitEvent(ThreadEventType.TASK_STARTED, {
        taskId: task.id,
        workerId: this.info.id,
        taskType: task.type
      });

      Logger.info(TAG, `Task ${task.id} started on worker ${this.info.id}`);
      return true;
    } catch (error) {
      this.info.status = ThreadStatus.ERROR;
      this.info.errorCount++;
      
      Logger.error(TAG, `Failed to execute task ${task.id} on worker ${this.info.id}: ${error}`);
      return false;
    }
  }

  /**
   * 处理任务超时
   */
  private handleTaskTimeout(): void {
    if (!this.currentTask) return;

    const result: TaskResult = {
      success: false,
      error: 'Task timeout',
      threadId: this.info.id,
      threadType: ThreadType.WORKER
    };

    if (this.currentTask.callback) {
      this.currentTask.callback(result);
    }

    this.emitEvent(ThreadEventType.TASK_TIMEOUT, {
      taskId: this.currentTask.id,
      workerId: this.info.id
    });

    // 重置状态
    this.info.status = ThreadStatus.IDLE;
    this.info.currentTask = undefined;
    this.currentTask = null;
    this.taskTimeout = null;

    Logger.warn(TAG, `Task timeout on worker ${this.info.id}`);
  }

  /**
   * 检查Worker是否可用
   */
  public isAvailable(): boolean {
    return this.worker !== null && this.info.status === ThreadStatus.IDLE;
  }

  /**
   * 终止Worker
   */
  public terminate(): void {
    if (this.worker) {
      try {
        this.worker.terminate();
      } catch (error) {
        Logger.error(TAG, `Failed to terminate worker ${this.info.id}: ${error}`);
      }
      this.worker = null;
    }

    if (this.taskTimeout) {
      clearTimeout(this.taskTimeout);
      this.taskTimeout = null;
    }

    this.info.status = ThreadStatus.TERMINATED;
  }

  /**
   * 发送事件
   */
  private emitEvent(type: ThreadEventType, data: ESObject): void {
    if (this.eventCallback) {
      const event: ThreadEvent = {
        type: type,
        timestamp: Date.now(),
        data: data,
        threadId: this.info.id
      };
      this.eventCallback(event);
    }
  }
}

/**
 * Worker线程池管理器
 */
export class WorkerPool {
  private static instance: WorkerPool;
  private workers: Map<string, WorkerWrapper> = new Map();
  private taskQueue: ThreadTask[] = [];
  private config: WorkerPoolConfig;
  private eventListeners: ThreadEventListener[] = [];
  private cleanupTimer: number | null = null;
  private isInitialized: boolean = false;

  private constructor(config?: Partial<WorkerPoolConfig>) {
    this.config = {
      maxWorkers: config?.maxWorkers || DEFAULT_WORKER_POOL_CONFIG.maxWorkers,
      workerTimeout: config?.workerTimeout || DEFAULT_WORKER_POOL_CONFIG.workerTimeout,
      taskQueueSize: config?.taskQueueSize || DEFAULT_WORKER_POOL_CONFIG.taskQueueSize,
      autoCleanup: config?.autoCleanup !== undefined ? config.autoCleanup : DEFAULT_WORKER_POOL_CONFIG.autoCleanup,
      cleanupInterval: config?.cleanupInterval || DEFAULT_WORKER_POOL_CONFIG.cleanupInterval
    };
  }

  /**
   * 获取单例实例
   */
  public static getInstance(config?: Partial<WorkerPoolConfig>): WorkerPool {
    if (!WorkerPool.instance) {
      WorkerPool.instance = new WorkerPool(config);
    }
    return WorkerPool.instance;
  }

  /**
   * 初始化线程池
   */
  public async initialize(): Promise<boolean> {
    if (this.isInitialized) {
      return true;
    }

    try {
      // 启动自动清理
      if (this.config.autoCleanup) {
        this.startAutoCleanup();
      }

      this.isInitialized = true;
      Logger.info(TAG, 'Worker pool initialized successfully');
      return true;
    } catch (error) {
      Logger.error(TAG, `Failed to initialize worker pool: ${error}`);
      return false;
    }
  }

  /**
   * 创建Worker线程
   */
  public createWorker(name: string, scriptPath: string): string | null {
    if (this.workers.size >= this.config.maxWorkers) {
      Logger.warn(TAG, 'Worker pool is full');
      return null;
    }

    const workerId: string = generateWorkerId();
    const worker: WorkerWrapper = new WorkerWrapper(
      workerId,
      name,
      scriptPath,
      (event) => this.handleWorkerEvent(event)
    );

    this.workers.set(workerId, worker);
    Logger.info(TAG, `Worker ${workerId} created: ${name}`);
    return workerId;
  }

  /**
   * 提交任务
   */
  public submitTask(task: ThreadTask): boolean {
    if (!this.isInitialized) {
      Logger.error(TAG, 'Worker pool not initialized');
      return false;
    }

    // 检查队列大小
    if (this.taskQueue.length >= this.config.taskQueueSize) {
      this.emitEvent(ThreadEventType.POOL_FULL, {
        queueSize: this.taskQueue.length,
        maxSize: this.config.taskQueueSize
      });
      return false;
    }

    // 尝试立即分配任务
    if (this.assignTaskToWorker(task)) {
      return true;
    }

    // 添加到队列
    this.addTaskToQueue(task);
    return true;
  }

  /**
   * 分配任务到Worker
   */
  private assignTaskToWorker(task: ThreadTask): boolean {
    const availableWorker: WorkerWrapper | null = this.findAvailableWorker();
    if (availableWorker) {
      return availableWorker.executeTask(task);
    }
    return false;
  }

  /**
   * 查找可用的Worker
   */
  private findAvailableWorker(): WorkerWrapper | null {
    for (const worker of this.workers.values()) {
      if (worker.isAvailable()) {
        return worker;
      }
    }
    return null;
  }

  /**
   * 添加任务到队列
   */
  private addTaskToQueue(task: ThreadTask): void {
    // 按优先级插入队列
    const priority: number = getTaskPriorityWeight(task.priority);
    let insertIndex: number = this.taskQueue.length;

    for (let i = 0; i < this.taskQueue.length; i++) {
      const queueTaskPriority: number = getTaskPriorityWeight(this.taskQueue[i].priority);
      if (priority > queueTaskPriority) {
        insertIndex = i;
        break;
      }
    }

    this.taskQueue.splice(insertIndex, 0, task);
    Logger.info(TAG, `Task ${task.id} added to queue at position ${insertIndex}`);
  }

  /**
   * 处理队列中的任务
   */
  private processTaskQueue(): void {
    while (this.taskQueue.length > 0) {
      const task: ThreadTask | undefined = this.taskQueue.shift();
      if (!task) break;

      // 检查任务是否超时
      if (isTaskTimeout(task, Date.now())) {
        if (task.callback) {
          const timeoutResult: TaskResult = {
            success: false,
            error: 'Task timeout in queue',
            threadType: ThreadType.WORKER
          };
          task.callback(timeoutResult);
        }
        continue;
      }

      // 尝试分配任务
      if (!this.assignTaskToWorker(task)) {
        // 放回队列开头
        this.taskQueue.unshift(task);
        break;
      }
    }
  }

  /**
   * 处理Worker事件
   */
  private handleWorkerEvent(event: ThreadEvent): void {
    // 转发事件给监听器
    this.emitEvent(event.type, event.data);

    // 在任务完成或失败后处理队列
    if (event.type === ThreadEventType.TASK_COMPLETED || event.type === ThreadEventType.TASK_FAILED) {
      this.processTaskQueue();
    }
  }

  /**
   * 获取Worker信息
   */
  public getWorkerInfo(workerId: string): WorkerThreadInfo | null {
    const worker: WorkerWrapper | undefined = this.workers.get(workerId);
    return worker ? worker.info : null;
  }

  /**
   * 获取所有Worker信息
   */
  public getAllWorkersInfo(): WorkerThreadInfo[] {
    const infos: WorkerThreadInfo[] = [];
    for (const worker of this.workers.values()) {
      infos.push(worker.info);
    }
    return infos;
  }

  /**
   * 获取统计信息
   */
  public getStatistics(): WorkerPoolStatistics {
    const stats: WorkerPoolStatistics = {
      totalWorkers: this.workers.size,
      idleWorkers: 0,
      runningWorkers: 0,
      errorWorkers: 0,
      queuedTasks: this.taskQueue.length,
      totalTasks: 0
    };

    for (const worker of this.workers.values()) {
      switch (worker.info.status) {
        case ThreadStatus.IDLE:
          stats.idleWorkers++;
          break;
        case ThreadStatus.RUNNING:
          stats.runningWorkers++;
          break;
        case ThreadStatus.ERROR:
          stats.errorWorkers++;
          break;
      }
      stats.totalTasks += worker.info.taskCount;
    }

    return stats;
  }

  /**
   * 销毁Worker
   */
  public destroyWorker(workerId: string): boolean {
    const worker: WorkerWrapper | undefined = this.workers.get(workerId);
    if (!worker) {
      return false;
    }

    worker.terminate();
    this.workers.delete(workerId);
    Logger.info(TAG, `Worker ${workerId} destroyed`);
    return true;
  }

  /**
   * 清理所有Worker
   */
  public destroy(): void {
    // 停止自动清理
    if (this.cleanupTimer) {
      clearInterval(this.cleanupTimer);
      this.cleanupTimer = null;
    }

    // 终止所有Worker
    for (const worker of this.workers.values()) {
      worker.terminate();
    }
    this.workers.clear();

    // 清空任务队列
    this.taskQueue = [];
    this.isInitialized = false;

    Logger.info(TAG, 'Worker pool destroyed');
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

  /**
   * 启动自动清理
   */
  private startAutoCleanup(): void {
    this.cleanupTimer = setInterval(() => {
      this.cleanup();
    }, this.config.cleanupInterval);
  }

  /**
   * 清理无效Worker和超时任务
   */
  private cleanup(): void {
    // 清理错误的Worker
    for (const workerEntry of this.workers.entries()) {
      const workerId: string = workerEntry[0];
      const worker: WorkerWrapper = workerEntry[1];
      if (worker.info.status === ThreadStatus.ERROR || 
          worker.info.status === ThreadStatus.TERMINATED) {
        this.destroyWorker(workerId);
      }
    }

    // 清理超时的队列任务
    const currentTime: number = Date.now();
    this.taskQueue = this.taskQueue.filter((task: ThreadTask<ESObject, ESObject>) => {
      const isTimeout: boolean = isTaskTimeout(task, currentTime);
      if (isTimeout && task.callback) {
        const cleanupTimeoutResult: TaskResult = {
          success: false,
          error: 'Task timeout in queue',
          threadType: ThreadType.WORKER
        };
        task.callback(cleanupTimeoutResult);
      }
      return !isTimeout;
    });

    Logger.debug(TAG, 'Cleanup completed');
  }
}

// 导出单例实例
export const workerPool: WorkerPool = WorkerPool.getInstance(); 